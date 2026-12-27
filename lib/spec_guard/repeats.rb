# frozen_string_literal: true

require_relative "assertion_counter"
require_relative "certain"

module SpecGuard
  # How often each assertion under a node runs, one number for each. It is nil for
  # one in a loop whose size is not known.
  class Repeats < AssertionCounter
    # `helpers` are the methods of the file that assert something.
    def self.of(node, lists, helpers)
      node.nil? ? [] : new(lists, helpers).tap { |visitor| node.accept(visitor) }.found
    end

    attr_reader :found

    def initialize(lists, helpers)
      super()
      @lists = lists
      @helpers = helpers
      @found = []
      @times = 1
    end

    def visit_call_node(node)
      @found << @times if assertion?(node) || @helpers.include?(node.name.to_s)
      [node.receiver, node.arguments].compact.each { |part| part.accept(self) }
      repeated(times(node)) { node.block&.accept(self) }
    end

    def visit_for_node(node) = repeated(@lists.size(node.collection)) { super }

    def visit_while_node(_node) = repeated(nil) { super }
    alias visit_until_node visit_while_node

    private

    # A block given to a method of the example itself, such as `travel_to`, is
    # taken to run once, and so is one for the error in `to raise_error do |error|`.
    def times(node)
      return 1 if node.receiver.nil? || Certain::CALLERS.include?(node.name) || VERBS.include?(node.name.to_s)

      @lists.size(node)
    end

    def repeated(times)
      outside = @times
      @times = (outside * times if outside && times)
      yield
      @times = outside
    end
  end
end
