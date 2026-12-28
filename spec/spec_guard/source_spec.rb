# frozen_string_literal: true

require "spec_helper"

RSpec.describe SpecGuard::Source do
  def text(code)
    source = described_class.new(code)
    source.text(source.root.statements)
  end

  {
    "comments" => ["a(1) # one\n# two\nb", "a(1)\nb"],
    "embedded documents" => ["a\n=begin\nx\n=end\nb", "a\nb"],
    "line breaks" => ["a(1,\n  2)\n  .b", "a(1, 2).b"],
    "Windows line endings" => ["a <<~X\r\n  one\r\nX\r\nb\r\n", "a <<~X\n  one\nX\nb\n"],
    "semicolons" => ["a; b;", "a\nb"],
    "the spaces in a word list" => ["%w[a  b\n c]", "%w[a b c]"],
    "a tag" => ['it "a", guard: true do; x; end', 'it "a" do; x; end'],
    "a tag with a list" => ['it("a", intent: %w[o#I1 o#I2]) { x }', 'it("a") { x }'],
    "which clause a tag names" => ['it("a", guard: "o#I1") { x }', 'it("a", guard: "o#I2") { x }'],
    "a bare tag before a flag" => ['it("a", :guard, :js) { x }', 'it("a", :js) { x }'],
    "a tag after an option" => ['it("a", js: true, guard: "o#I1") { x }', 'it("a", js: true) { x }'],
    "tags before an option" => ['it("a", guard: true, intent: "o#I1", js: true) { x }', 'it("a", js: true) { x }'],
    "a tag between options" => ['it("a", js: 1, guard: true, b: 2) { x }', 'it("a", js: 1, b: 2) { x }'],
    "a tag in braces" => ['it("a", { js: true, guard: true }) { x }', 'it("a", { js: true }) { x }'],
    "a tag alone in braces" => ['it("a", { guard: true }) { x }', 'it("a") { x }'],
    "a tag on an example with no name" => ['it(nil, guard: "o#I1") { x }', "it { x }"],
    "a tag with no name at all" => ["it(guard: true) { x }", "it { x }"],
    "a tag on a group" => ['context("a", guard: true) { it("b", guard: true) { x } }', 'context("a") { it("b") { x } }']
  }.each do |what, (one, other)|
    it("ignores #{what}") { expect(text(one)).to eq(text(other)) }
  end

  {
    "the spaces in a string" => ['a("b  c")', 'a("b c")'],
    "what a heredoc says" => ["a <<~X\n  one\nX\n", "a <<~X\n  two\nX\n"],
    "where a statement ends" => ["a\n-b", "a - b"],
    "two arguments made one" => ["a b, -1", "a b -1"],
    "an option next to a tag" => ['it("a", js: true, guard: true) { x }', 'it("a", js: false, guard: true) { x }'],
    "an empty hash next to a tag" => ['it("a", {}, guard: true) { x }', 'it("a", guard: true) { x }'],
    "an option that went with the tag" => ['it("a", guard: true, js: true) { x }', 'it("a") { x }'],
    "a word like a tag in another call" => ['create("a", guard: true)', 'create("a")'],
    "what a shared group is given" => ['it_behaves_like("a", guard: true)', 'it_behaves_like("a")']
  }.each do |what, (one, other)|
    it("sees #{what}") { expect(text(one)).not_to eq(text(other)) }
  end

  it "reads what comes after a heredoc on its line" do
    one = described_class.new("a(<<~X) { b }\n  one\nX\n")
    other = described_class.new("a(<<~X) { c }\n  one\nX\n")

    expect([one, other].map { |source| source.text(source.root.statements.body.first.block) }.uniq.size).to eq(2)
  end
end
