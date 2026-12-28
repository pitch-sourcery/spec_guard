# frozen_string_literal: true

require "spec_helper"

# Whether an example that left its place is still there.
RSpec.describe SpecGuard::Diff::Matching do
  let(:line) { "it { is_expected.to be_valid }" }
  let(:user) { "RSpec.describe 'User' do\n  subject { build(:user) }\n  #{line}\nend\n" }

  def reports(before, after)
    init_repository
    [before, after].each_with_index do |files, index|
      git "rm", "-rfq", "--ignore-unmatch", "." if index == 1
      files.each { |name, body| write "spec/#{name}_spec.rb", body }
      write "app.rb", ""
      commit if index.zero?
    end
    SpecGuard::Diff.new(project, all: true).call.findings.map { |finding| [finding.code, finding.path] }
  end

  it "reports an example that is gone, when another group gets the same line" do
    team = user.gsub("User", "Team").sub(":user", ":team")

    expect(reports({ "user" => user }, { "team" => team })).to eq([["proof/removed", "spec/user_spec.rb"]])
  end

  it "reports the same within one file, when the group is still there" do
    body = <<~RUBY
      RSpec.describe User do
        context("admin") { subject { build(:admin) }; #{line}; it("is an admin") { expect(subject).to be_admin } }
        context("guest") { subject { build(:guest) }; it("is a guest") { expect(subject).to be_guest } }
      end
    RUBY
    after = body.sub("#{line}; ", "").sub('it("is a guest")', "#{line}; it(\"is a guest\")")

    expect(reports({ "user" => body }, { "user" => after })).to eq([["proof/removed", "spec/user_spec.rb"]])
  end

  it "says nothing when an example moves with its setup, or its group gets a new name" do
    expect(reports({ "user" => user }, { "account" => user.sub("User", "Accounts") })).to be_empty
  end

  it "says nothing when a group gets a new name and another setup" do
    after = user.sub("User", "A user").sub("build(:user)", "create(:user)")

    expect(reports({ "user" => user }, { "user" => after })).to be_empty
  end

  it "says nothing when a group with a setup is put around an example" do
    after = user.sub(line, "context('new') { before { save }; let(:x) { 1 }; #{line} }")

    expect(reports({ "user" => user }, { "user" => after })).to be_empty
    expect(reports({ "user" => after }, { "user" => user })).to be_empty
  end

  describe "a guarded example that shares neither name nor code with a new one" do
    def example(name, body, tag: ", guard: true") = "it(\"#{name}\"#{tag}) { #{body} }"

    def messages(before, after)
      init_repository
      write "spec/order_spec.rb", "RSpec.describe Order do\n#{before.join("\n")}\nend\n"
      commit
      write "spec/order_spec.rb", "RSpec.describe Order do\n#{after.join("\n")}\nend\n"
      SpecGuard::Diff.new(project).call.findings.map { |finding| [finding.code, finding.message] }
    end

    it "is gone, and is not taken for the example that now stands where it stood" do
      found = messages([example("refuses a colleague", "expect(old_a).to be(false)"),
                        example("lets in the owner", "expect(old_b).to be(true)")],
                       [example("lets in only the owner", "expect(new_b).to be(true)"),
                        example("shows a title", "expect(new_z).to be(true)")])

      expect(found).to contain_exactly(
        ["proof/removed", /“refuses a colleague” is gone from this file, was rewritten, or lost its tag/],
        ["proof/changed", /“lets in the owner” is now “lets in only the owner”, and changed/]
      )
    end

    it "is not taken for another one only because both are in a group with a long name" do
      group = ->(line) { "context(\"when the order was sent back to the shop last week\") { #{line} }" }
      found = messages([group.call(example("refuses a refund", "expect(a).to be(1)"))],
                       [group.call(example("shows a title", "expect(b).to be(1)"))])

      expect(found.map(&:first)).to eq(["proof/removed"])
    end

    it "is matched with the name most like its own, wherever that stands" do
      found = messages([example("takes an order that is confirmed", "expect(a).to be(1); expect(b).to be(2)"),
                        example("refuses an order with no draft", "expect(c).to be(3)")],
                       [example("refuses an order that has no draft", "expect(d).to be(3)"),
                        example("takes an order once it is confirmed", "expect(e).to be(1); expect(f).to be(2)")])

      expect(found.map(&:first)).to eq(["proof/changed", "proof/changed"])
      expect(found.map(&:last)).to include(/confirmed” is now “takes an order once/,
                                           /no draft” is now “refuses an order that/)
    end

    it "is named with its groups when many have the same name" do
      groups = ["when the order is late", "when the order is paid"].map do |group|
        ->(value) { "context(\"#{group}\") { #{example('ships', "expect(#{value}).to be(1)")} }" }
      end
      found = messages([groups[0].call("a"), groups[1].call("b")],
                       ["context(\"when an invoice was sent\") { #{example('ships', 'expect(c).to be(1)')} }",
                        groups[1].call("d")])

      expect(found).to contain_exactly(
        ["proof/changed", /in “when the order is late” is now “ships” in “when an invoice was sent”, and changed/],
        ["proof/changed", /“ships” in “when the order is paid” changed/]
      )
    end

    it "is still found when it moved whole to another file and another one took its place" do
      init_repository
      moved = example("ships", "expect(1).to eq(1)")
      write "spec/a_spec.rb", "RSpec.describe(1) do\n#{moved}\nend\n"
      commit
      write "spec/a_spec.rb", "RSpec.describe(1) do\n#{example('bills', 'expect(2).to eq(2)')}\nend\n"
      write "spec/b_spec.rb", "RSpec.describe(1) do\n#{moved}\nend\n"

      expect(SpecGuard::Diff.new(project).call).to be_clean
    end
  end

  it "names an example with no description by its code, and by its group when another has the same" do
    init_repository
    body = <<~RUBY
      RSpec.describe User do
        context("admin") { subject { build(:admin) }; #{line} }
        context("guest") { subject { build(:guest) }; #{line} }
        it { is_expected.to be_saved }
      end
    RUBY
    write "spec/user_spec.rb", body
    commit
    write "spec/user_spec.rb", "RSpec.describe(User) { it(\"is new\") { expect(1).to eq(1) } }"

    expect(SpecGuard::Diff.new(project, all: true).call.findings.map(&:message))
      .to eq(["“is_expected.to be_valid” in “admin” is gone from this file",
              "“is_expected.to be_valid” in “guest” is gone from this file",
              "“is_expected.to be_saved” is gone from this file"])
  end
end
