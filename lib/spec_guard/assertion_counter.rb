# frozen_string_literal: true

require "prism"
require_relative "names"
require_relative "reach"
require_relative "runs"

module SpecGuard
  # Finds the assertions under a node, as one Runs for each. Code after a bare `return`
  # or `next` never runs.
  class AssertionCounter < Prism::Visitor
    # `helpers` maps the name of each method that asserts something to what it asserts.
    def self.of(node, assertions, helpers)
      new(assertions, helpers).tap { |visitor| node.accept(visitor) }.found
    end

    attr_reader :found

    def initialize(assertions, helpers)
      super()
      @assertions = assertions
      @helpers = helpers
      @names = Names.new
      @found = []
    end

    def visit_call_node(node)
      @found.concat(asserted(node))
      RspecCall.parts(node).each { |part| part.accept(self) }
    end

    def visit_if_node(node) = [node.predicate, *Reach.branches(node)].each { |part| part.accept(self) }
    alias visit_unless_node visit_if_node

    def visit_statements_node(node)
      node.body.each do |statement|
        statement.accept(self)
        break if Reach.jump?(statement)
      end
    end

    private

    # What a helper of the file asserts is known, so its name says nothing more.
    def asserted(node)
      called = @names.run_by(node).filter_map { |name| @helpers[name] }
      called.empty? && @assertions.assertion?(node) ? [Runs.once] : called
    end
  end
end
