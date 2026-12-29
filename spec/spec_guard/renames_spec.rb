# frozen_string_literal: true

require "spec_helper"

# A change that gives something a new name touches many examples. Each file here is
# compared with the one it became.
RSpec.describe SpecGuard::Renames do
  let(:brief) do
    <<~RUBY
      RSpec.describe BriefPolicy do
        let(:brief) { create(:brief, :sent) }

        it "lets the owner read a brief", guard: true do
          expect(policy_for(owner, brief)).to be_show
          expect(policy_for(owner, brief)).to be_edit
        end

        it "refuses everyone else once the brief is sent", guard: true do
          expect(policy_for(other, brief)).not_to be_show
        end

        it "names its stage" do
          expect(brief.stage).to eq("brief")
        end
      end
    RUBY
  end
  let(:proposal) { brief.gsub("brief", "proposal").gsub("Brief", "Proposal") }

  def findings(before, after, **)
    init_repository
    before.each { |path, body| write path, body }
    commit
    (before.keys - after.keys).each { |path| delete path }
    after.each { |path, body| write path, body }
    git "add", "-A"
    SpecGuard::Diff.new(project, all: true, **).call.findings
  end

  def codes(...) = findings(...).map { |finding| [finding.code, finding.path] }

  it "gives one notice for a new name, with the files it reached" do
    other = "RSpec.describe(1) { it(\"sends a brief\", guard: true) { expect(Brief.last).to be_sent } }\n"
    found = findings({ "spec/brief_policy_spec.rb" => brief, "spec/mail_spec.rb" => other },
                     { "spec/proposal_policy_spec.rb" => proposal,
                       "spec/mail_spec.rb" => other.sub("a brief", "a proposal").sub("Brief", "Proposal") })

    expect(found.map(&:code)).to eq(["spec/renamed"])
    expect(found.first.message).to start_with("“brief” is now “proposal”. Nothing else changed")
    expect(found.first.details.map(&:text)).to eq(["spec/mail_spec.rb: 1 example",
                                                   "spec/proposal_policy_spec.rb: 3 examples"])
  end

  it "says nothing when a file only gets a new name" do
    expect(codes({ "spec/a_spec.rb" => brief }, { "spec/b_spec.rb" => brief })).to be_empty
  end

  # What else a change with a new name can do, and what that is reported as.
  {
    "an example that is gone" => [/  it "refuses.*?end\n/m, "", "proof/removed"],
    "an example without a tag that is gone" => [/  it "names.*?end\n/m, "", "proof/removed"],
    "an assertion that is gone" => [/^.*be_edit\n/, "", "proof/weakened"],
    "an example that is now skipped" => ['it "refuses', 'xit "refuses', "proof/skipped"],
    "another assertion" => ["not_to be_show", "to be_show", "proof/changed"],
    "another setup" => [":sent", ":draft", "setup/changed"]
  }.each do |what, (from, to, code)|
    it "still reports #{what}" do
      expect(proposal).to match(from)
      expect(codes({ "spec/brief_policy_spec.rb" => brief },
                   { "spec/proposal_policy_spec.rb" => proposal.sub(from, to) }))
        .to include([code, "spec/proposal_policy_spec.rb"])
    end
  end

  it "reports an old word that came back, because that is not the new name" do
    line = ->(word) { "RSpec.describe(1) { it(\"a\", guard: true) { expect(stage).to eq(\"#{word}\") } }\n" }
    files = lambda { |policy, word|
      { "spec/#{policy}_policy_spec.rb" => send(policy), "spec/a_spec.rb" => line.call(word) }
    }

    expect(codes(files.call("brief", "proposal"), files.call("proposal", "brief")))
      .to contain_exactly(["proof/changed", "spec/a_spec.rb"], ["spec/renamed", "spec/proposal_policy_spec.rb"])
  end

  it "reports an old word that came back in the setup" do
    line = lambda do |word|
      "RSpec.describe(1) { let(:stage) { \"#{word}\" }; it(\"a\", guard: true) { expect(stage).to be_open } }\n"
    end
    files = lambda { |policy, word|
      { "spec/#{policy}_policy_spec.rb" => send(policy), "spec/a_spec.rb" => line.call(word) }
    }

    expect(codes(files.call("brief", "proposal"), files.call("proposal", "brief")))
      .to contain_exactly(["setup/changed", "spec/a_spec.rb"], ["spec/renamed", "spec/proposal_policy_spec.rb"])
  end

  it "tells two examples apart that differ only in the old and the new word" do
    both = lambda do |first, second|
      <<~RUBY
        RSpec.describe(1) do
          it("opens", guard: true) { expect(stage).to eq("#{first}") }
          it("opens", guard: true) { expect(stage).to eq("#{second}") }
        end
      RUBY
    end

    expect(codes({ "spec/brief_policy_spec.rb" => brief, "spec/a_spec.rb" => both.call("brief", "proposal") },
                 { "spec/proposal_policy_spec.rb" => proposal, "spec/a_spec.rb" => both.call("proposal", "brief") }))
      .to eq([["spec/renamed", "spec/proposal_policy_spec.rb"]])
  end

  it "finds the pair by its name when too much changed for git to see it" do
    rewritten = <<~RUBY
      RSpec.describe Proposal do
        it("lets the owner read a proposal", guard: true) { expect(1).to eq(1) }
      end
    RUBY
    found = codes({ "spec/brief_policy_spec.rb" => brief, "spec/brief_spec.rb" => brief.sub("Policy", "") },
                  { "spec/proposal_policy_spec.rb" => proposal, "spec/proposal_spec.rb" => rewritten })

    expect(found).to include(["proof/weakened", "spec/proposal_spec.rb"], ["proof/removed", "spec/proposal_spec.rb"])
  end

  it "follows a name that another file takes at once" do
    draft = brief.gsub("brief", "draft").gsub("Brief", "Draft").sub(":sent", ":new")

    expect(codes({ "spec/brief_policy_spec.rb" => brief, "spec/draft_policy_spec.rb" => draft },
                 { "spec/proposal_policy_spec.rb" => proposal, "spec/draft_policy_spec.rb" => draft }))
      .to eq([["spec/renamed", "spec/proposal_policy_spec.rb"]])
  end

  describe "a clause that names a renamed file" do
    def doc(path) = <<~DOC
      ---
      status: built
      intent:
        - id: I1
          clause: The owner reads it.
          evaluations:
            - #{path}
      ---
      # Reading

      ## History

      - 2026-12-01 — built.
    DOC

    it "has not moved its proof" do
      tagged = ->(body) { body.sub("guard: true", 'guard: "reading#I1"') }

      expect(codes({ "spec/brief_policy_spec.rb" => tagged.call(brief),
                     "docs/capabilities/reading.md" => doc("spec/brief_policy_spec.rb") },
                   { "spec/proposal_policy_spec.rb" => tagged.call(proposal),
                     "docs/capabilities/reading.md" => doc("spec/proposal_policy_spec.rb") }))
        .to eq([["spec/renamed", "spec/proposal_policy_spec.rb"]])
    end
  end

  it "learns only the part of a name that changed, in folders as well" do
    renamed = { "spec/briefs/sent_brief_policy_spec.rb" => "spec/proposals/sent_offer_policy_spec.rb",
                "spec/a/user_spec.rb" => "spec/b/c/user_spec.rb" }

    expect(described_class.new(renamed: renamed).vocabulary.words)
      .to eq(%w[briefs] => %w[proposals], %w[brief] => %w[offer])
  end
end
