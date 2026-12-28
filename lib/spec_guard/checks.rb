# frozen_string_literal: true

require_relative "repeats"

module SpecGuard
  # How often the assertions in the helpers and hooks of a file run.
  class Checks
    def initialize(lists, index)
      @lists = lists
      @index = index
    end

    # For the code in `nodes`, counting its loops, or nil when that is not known.
    def of(nodes)
      times = nodes.flat_map { |node| Repeats.of(node, @lists, helpers) }
      times.sum unless times.include?(nil)
    end

    private

    # The methods of the file that assert something, themselves or through another one.
    def helpers
      @helpers ||= begin
        found = names { |node| AssertionCounter.count(node.body).positive? }
        loop do
          more = names { |node| Names.in([node.body]).intersect?(found) } - found
          break found if more.empty?

          found += more
        end
      end
    end

    def names(&) = @index.methods.select(&).map { |node| node.name.to_s }
  end
end
