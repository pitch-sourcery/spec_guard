# frozen_string_literal: true

require "spec_helper"

# A clause that ends takes the proof that it was owed with it, but not the example.
RSpec.describe SpecGuard::Diff::Ended do
  # `ended` holds the line that ends each clause.
  def doc(ids = %w[I1 I2], **ended)
    clauses = ids.map { |id| ["  - id: #{id}", "    clause: Promise #{id}.", *ended[id.to_sym]].join("\n") }
    <<~DOC
      ---
      status: built
      intent:
      #{clauses.join("\n")}
      ---
      # Orders

      ## History

      - 2026-12-01 — built.
    DOC
  end

  def group(*examples) = "RSpec.describe(\"T\") do\n#{examples.join("\n")}\nend\n"

  def example(name, tag, body = "expect(a).to eq 1; expect(b).to eq 2")
    "it(#{name.inspect}#{", guard: #{tag.inspect}" unless tag.nil?}) { #{body} }"
  end

  # What is reported about a change, with the details under each notice. nil deletes a file.
  def report(before, after, **)
    init_repository
    before.each { |path, body| write path, body }
    commit
    after.each { |path, body| body ? write(path, body) : delete(path) }
    git "add", "-A"
    SpecGuard::Diff.new(project, **).call.findings.map { |finding| [finding.code, *finding.details.map(&:text)] }
  end

  def orders = "docs/capabilities/orders.md"

  def spec = "spec/order_spec.rb"

  def superseded = { I1: "    superseded_by: [ I2 ]\n    superseded_on: 2026-12-28" }

  def retired = { I1: "    retired_on: 2026-12-28" }
  let(:other) { example("keeps the other", "orders#I2", "expect(c).to eq 3") }
  let(:before) { { orders => doc, spec => group(example("cancels", "orders#I1"), other) } }

  # What the example became, and the notice for it. nil is for none.
  {
    "has another tag" => ['it("cancels", guard: "orders#I2") { expect(a).to eq 1; expect(b).to eq 2 }', nil],
    "has no tag" => ['it("cancels") { expect(a).to eq 1; expect(b).to eq 2 }', nil],
    "lost an assertion" => ['it("cancels", guard: "orders#I2") { expect(a).to eq 1 }', "proof/weakened"],
    "lost an assertion and its tag" => ['it("cancels") { expect(a).to eq 1 }', "proof/weakened"],
    "is empty" => ['it("cancels", guard: "orders#I2") { }', "proof/weakened"],
    "is skipped" => ['xit("cancels") { expect(a).to eq 1; expect(b).to eq 2 }', "proof/skipped"],
    "never runs" => ['shared_examples("s") { it("cancels") { expect(a).to eq 1; expect(b).to eq 2 } }', "proof/unused"]
  }.each do |what, (now, code)|
    it "reports #{code || 'nothing'} for an example that #{what}, however its clause ended" do
      [superseded, retired].each do |ended|
        expect(report(before, { orders => doc(**ended), spec => group(now, other) }))
          .to contain_exactly(["intent/deactivated"], *([[code]] if code))
      end
    end
  end

  # What is expected when a promise changes, told with the notice for the clause.
  {
    "is gone" => ["", "is gone from this file, was rewritten, or lost its tag"],
    "checks something else" => ['it("cancels", guard: "orders#I2") { expect(a).to eq 1; expect(b).to eq 9 }',
                                "changed: confirm it can still fail for the same reason"],
    "is left out" => ['it("cancels", guard: false) { expect(a).to eq 1; expect(b).to eq 2 }',
                      "is now left out with `guard: false`"]
  }.each do |what, (now, message)|
    it "tells with the clause that its example #{what}" do
      expect(report(before, { orders => doc(**superseded), spec => group(now, other) }))
        .to eq([["intent/deactivated", "#{spec}:2: “cancels”, which proved orders#I1, #{message}"]])
    end
  end

  it "reports a case lost from a loop around it or in its helper" do
    loops = lambda do |list, tag|
      group("#{list}.each { |a| #{example('cancels', tag)} }",
            "def chk = #{list}.each { |z| expect(z).to eq 2 }", example("checks", tag, "chk"), other)
    end

    expect(report({ orders => doc, spec => loops.call("[1, 2]", "orders#I1") },
                  { orders => doc(**retired), spec => loops.call("[1]", nil) }))
      .to contain_exactly(["intent/deactivated"], ["setup/weakened"], ["setup/weakened"])
  end

  it "reports an example once when it proves an active clause as well" do
    both = ->(body) { group(example("cancels", %w[orders#I1 orders#I2], body)) }

    expect(report({ orders => doc, spec => both.call("expect(a).to eq 1; expect(b).to eq 2") },
                  { orders => doc(**retired), spec => both.call("expect(a).to eq 1") }))
      .to contain_exactly(["intent/deactivated"], ["proof/weakened"])
  end

  it "follows one that moved to another file" do
    expect(report(before, { orders => doc(**superseded), spec => group(other),
                            "spec/buy_spec.rb" => group(example("cancels", "orders#I2")) }))
      .to eq([["intent/deactivated"]])
  end

  describe "a clause that has no notice of its own ending" do
    let(:gone) do
      "#{spec}:2: “cancels”, which proved orders#I1, is gone from this file, was rewritten, or lost its tag"
    end

    it "tells it with the clause that was deleted" do
      expect(report(before, { orders => doc(%w[I2]), spec => group(other) })).to eq([["intent/vanished", gone]])
    end

    it "tells it once with the doc that was deleted" do
      both = gone.sub("orders#I1", "orders#I1 and orders#I2")

      expect(report({ orders => doc, spec => group(example("cancels", %w[orders#I1 orders#I2]), example("a", true)) },
                    { orders => nil, spec => group(example("a", true)) })).to eq([["doc/removed", both]])
    end

    it "reports it when the doc cannot be read, or when the clause ended before" do
      expect(report(before, { orders => "---\nintent: {{\n---\n", spec => group(other) }))
        .to contain_exactly(["doc/unreadable"], ["proof/removed"])
      expect(report(before.merge(orders => doc(**retired)), { spec => group(other) })).to eq([["proof/removed"]])
    end
  end

  # The example of the ended clause stays. Another one, much like it, goes.
  {
    "of the clause that came instead" => ["orders#I2", "orders#I2"],
    "that is guarded without a clause" => [true, true],
    "without a tag" => [nil, nil]
  }.each do |what, (tag, retagged)|
    it "is not taken for an example #{what} that is gone" do
      twin = "context(\"y\") { #{example('cancels', tag, 'expect(c).to eq 3')} }"
      stays = ->(with) { "context(\"x\") { #{example('cancels', with)} }" }

      expect(report({ orders => doc, spec => group(stays.call("orders#I1"), twin, example("b", "orders#I2")) },
                    { orders => doc(**superseded), spec => group(stays.call(retagged), example("b", "orders#I2")) },
                    all: true))
        .to contain_exactly(["intent/deactivated"], ["proof/removed"])
    end
  end

  it "is not taken for its double in another file when it moves" do
    expect(report(before.merge("spec/a_spec.rb" => group(example("cancels", true), example("a", true))),
                  { orders => doc(**superseded), spec => group(other), "spec/a_spec.rb" => group(example("a", true)),
                    "spec/buy_spec.rb" => group(example("cancels", "orders#I2")) }))
      .to contain_exactly(["intent/deactivated"], ["proof/removed"])
  end
end
