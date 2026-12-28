# frozen_string_literal: true

require_relative "names"
require_relative "repeats"

module SpecGuard
  # What counts as an assertion in one spec file, and how often each one runs.
  class Assertions
    SUBJECTS = %w[expect is_expected are_expected expect_any_instance_of expect_all_instances_of].freeze
    VERBS = %w[to not_to to_not].freeze
    # Such as `assert_equal`, `sidekiq_assert_enqueued_jobs`, `should_receive`, and the
    # `expects` of Mocha.
    NAMED = /(?:\A|_)(?:assert|refute)(?:_|\z)|\Ashould(?:_|\z)|\Aexpects?_|\Aexpects\z/

    # Reads one name from the settings, where `*` stands for any text.
    def self.pattern(name) = /\A#{Regexp.escape(name).gsub('\*', '.*')}\z/

    # `methods` are those that the file defines, and `names` the assertions of the project.
    def initialize(source, lists, methods, names: [])
      @source = source
      @lists = lists
      @methods = methods
      @named = Regexp.union(NAMED, *names.map { |name| self.class.pattern(name) })
    end

    # `expect(x)` counts only with its `.to`, which can also follow later, on a variable.
    def assertion?(node)
      name = node.name.to_s
      return @named.match?(name) unless SUBJECTS.include?(name) || VERBS.include?(name)

      VERBS.include?(name) && subject?(@lists.resolve(node.receiver))
    end

    # The assertions in some code, as one Runs for each. A call of one of the `helpers`
    # counts for what it asserts. Without `loops`, each counts once, as it is written.
    def in(nodes, helpers, loops: true)
      nodes.compact.flat_map { |node| (loops ? Repeats : AssertionCounter).of(node, self, helpers) }
    end

    # The methods of the file that assert something, themselves or through another one,
    # each as a single assertion.
    def helpers
      @helpers ||= names_of_helpers.flat_map { |name| [name, ".#{name}"] }.to_h { |name| [name, Runs.once] }
    end

    # How often a call runs its block, or nil when that is not known. A block given to a
    # method of the example itself, such as `travel_to`, is taken to run once, and so is
    # one for the error in `to raise_error do |error|`.
    def times(node)
      return 1 if node.receiver.nil? || Certain::CALLERS.include?(node.name) || VERBS.include?(node.name.to_s)

      @lists.size(node)
    end

    def size(list) = @lists.size(list)

    # What a loop of an unknown size is known by.
    def loop_name(list, name) = [@source.text(list), name].join(".")

    private

    def subject?(node)
      node.is_a?(Prism::CallNode) && node.receiver.nil? && SUBJECTS.include?(node.name.to_s)
    end

    def names_of_helpers
      found = names { |node| self.in([node.body], {}, loops: false).any? }
      loop do
        more = names { |node| Names.in([node.body]).intersect?(found) } - found
        break found if more.empty?

        found += more
      end
    end

    def names(&) = @methods.select(&).map { |node| node.name.to_s }
  end
end
