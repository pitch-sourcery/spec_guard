# frozen_string_literal: true

module SpecGuard
  # How often assertions run. Those in a loop of a size that is not known are counted
  # apart, by that loop, so that the rest can still be compared.
  class Runs
    # Maps the loops of an unknown size around some assertions to how often these run in
    # one round of them.
    attr_reader :counts

    def self.none = @none ||= new({})

    def self.once = @once ||= new({ [] => 1 })

    def self.sum(list) = list.sum(none)

    def initialize(counts)
      @counts = counts.reject { |_, count| count.zero? }
    end

    def +(other) = Runs.new(counts.merge(other.counts) { |_, one, another| one + another })

    # A number, or what runs in each round of something else.
    def *(other)
      other = Runs.new({ [] => other }) if other.is_a?(Integer)
      products = counts.to_a.product(other.counts.to_a).map do |(loops, count), (others, times)|
        Runs.new({ (loops + others).sort => count * times })
      end
      Runs.sum(products)
    end

    # The same in a loop of an unknown size.
    def within(loop) = self * Runs.new({ [loop] => 1 })

    # With each unknown loop taken to run once.
    def total = counts.values.sum

    def known? = counts.keys.all?(&:empty?)

    # Only when that is certain, however often the unknown loops run.
    def fewer_than?(other)
      counts != other.counts && counts.all? { |loops, count| count <= other.counts.fetch(loops, 0) }
    end

    # How this compares with how often they ran before, in words.
    def fewer(before)
      return "runs its assertions less often than before" unless known? && before.known?

      "runs its assertions #{Wording.count(total, 'time')}, not #{before.total} as before"
    end

    def to_s = counts.sort.inspect
  end
end
