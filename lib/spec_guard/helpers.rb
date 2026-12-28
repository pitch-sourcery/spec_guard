# frozen_string_literal: true

require_relative "runs"

module SpecGuard
  # What each method that an example can call asserts, by its name.
  class Helpers
    # With `loops`, the loops in a method count, and otherwise only what is written.
    def initialize(definitions, loops:)
      @methods = definitions.select(&:method?).each_with_object({}) do |found, methods|
        found.names.each { |name| (methods[name] ||= []) << found }
      end
      @loops = loops
      @found = {}
    end

    # nil for one that asserts nothing, or is not known.
    def [](name)
      @found.fetch(name) do
        # One that calls itself adds nothing more.
        @found[name] = nil
        all = @methods.fetch(name, []).flat_map { |method| method.asserted(self, loops: @loops) }
        @found[name] = Runs.sum(all) if all.any?
      end
    end

    # The same, but one that asserts less than it did in `before` counts as it did then.
    def since(before)
      lambda do |name|
        was = before[name]
        now = self[name]
        was && now&.fewer_than?(was) ? was : now
      end
    end
  end
end
