# frozen_string_literal: true

require_relative "assertion_counter"
require_relative "certain"

module SpecGuard
  # The same, with how often the loops around each assertion run it.
  class Repeats < AssertionCounter
    def initialize(...)
      super
      @round = Runs.once
    end

    def visit_call_node(node)
      @found.concat(asserted(node).map { |runs| runs * @round })
      inside, outside = RspecCall.parts(node).partition { |part| ![node.receiver, node.arguments].include?(part) }
      outside.each { |part| part.accept(self) }
      return if inside.empty?

      repeated(@assertions.times(node), -> { @assertions.loop_name(node.receiver, node.name) }) do
        inside.each { |part| part.accept(self) }
      end
    end

    def visit_for_node(node)
      repeated(@assertions.size(node.collection), -> { @assertions.loop_name(node.collection, :each) }) { super }
    end

    def visit_while_node(node) = repeated(nil, -> { @assertions.loop_name(node.predicate, :while) }) { super }
    alias visit_until_node visit_while_node

    private

    def repeated(times, name)
      outside = @round
      @round = times ? outside * times : outside.within(name.call)
      yield
      @round = outside
    end
  end
end
