# frozen_string_literal: true

require "digest"
require_relative "assertion_counter"
require_relative "repeats"
require_relative "setup"

module SpecGuard
  # One example in a spec file, with what is needed to tell whether it changed.
  # Reading its code is left until something asks, because most never do.
  class Example
    attr_reader :path, :references

    # `groups` are the groups around the call, outermost first. `uses` finds what
    # runs the shared group around it, and `lists` knows the size of those in the file.
    # Two that differ only in the words of the `vocabulary` are equal.
    def initialize(path:, source:, call:, groups:, references:, setup:, uses:, lists:, vocabulary:)
      @path = path
      @source = source
      @call = call
      @groups = groups
      @references = references.uniq
      @scoped = setup
      @shared_uses = uses
      @lists = lists
      @vocabulary = vocabulary
      @setting = [call, *groups.reverse].map(&:guard).find { |guard| !guard.nil? }
    end

    def line = @call.line

    def name = @call.description

    # Its name, or its code when it has none.
    def title = name || @call.code

    # What it is known by.
    def known_name = @known_name ||= @vocabulary.canonical(name)

    # The words in its name.
    def words = @words ||= words_of([known_name])

    # The same, with those in the groups around it. The outermost group is left out,
    # because most examples in a file share it.
    def all_words = @all_words ||= words_of([*place.drop(1), known_name])

    def guarded? = references.any? || @setting == true

    # The groups around it, by what they are known by.
    def place = @place ||= @groups.map { |group| @vocabulary.canonical(group.description) }

    # The description of the nearest one.
    def group_name = @groups.last&.description

    # Where it is, for an example with no name to know it by.
    def nameless_place = name.nil? ? place : nil

    # Left out with `guard: false`.
    def exempt? = references.empty? && @setting == false

    # Guarded on its own account, with no written clause.
    def standalone? = guarded? && references.empty?

    # The shared groups around it. One with metadata can be included by that alone,
    # so it is left out.
    def shared_groups = @groups.select { |group| group.shared? && group.plain? }

    # The nearest one.
    def shared_group = shared_groups.last

    # The scopes around it, innermost first.
    def scopes = @scoped.scopes

    # Those that are part of the nearest shared group.
    def shared_scopes = @shared_scopes ||= scopes.take(1 + scopes.index { |scope| scope.around.equal?(shared_group) })

    def node = @call.node

    def unwritten? = @call.unwritten?

    def skipped?
      return @skipped if defined?(@skipped)

      @skipped = left_out? || @scoped.skips?(@call.inclusion? ? [] : Certain.in([@call.body]))
    end

    # The conditions in its own code that can skip it.
    def own_skips = uses.count { |name| @scoped.skip?(name) } + (@call.conditional? ? 1 : 0)

    # The same, with those in what it depends on.
    def skips = own_skips + setup.count { |definition| skippable?(definition) }

    def skippable?(definition) = @scoped.skippable?(definition)

    # How often it runs, or nil when that is not known.
    def cases = @scoped.cases

    # Whether it stands for the examples of a shared group.
    def inclusion? = @call.inclusion?

    # Its own, and those in the setup it uses. The first one in a method it calls
    # is counted as its own.
    def assertions = own_assertions + @scoped.assertions - helpers.map { |name| name.delete_prefix(".") }.uniq.size

    # Each call of a method that asserts counts as one.
    def own_assertions
      @own_assertions ||= AssertionCounter.count(@call.block) + uses.count { |name| helpers.include?(name) } +
                          (@call.inclusion? ? 1 : 0)
    end

    # How often its assertions run in all, counting the loops in its own code, or nil
    # when that is not known.
    def checks = (repeats.sum unless repeats.include?(nil))

    # How often every one of its assertions runs, or nil when that is not known.
    def rounds = (repeats.min unless repeats.include?(nil))

    # How often the assertions in its setup run, as far as that is known.
    def setup_checks = @scoped.checks

    # Changes when what the example does changes. Its tags do not count.
    def digest
      @digest ||= Digest::SHA256.hexdigest([*@call.untagged_arguments.map { |node| @source.text(node) },
                                            body].join("\n"))
    end

    # The same without the description.
    def body = @body ||= Digest::SHA256.hexdigest(@call.block ? @source.text(@call.block) : "")

    # What the digest is made of, with the words as they are written.
    def exact = @exact ||= [*@call.untagged_arguments, *@call.block].map { |node| @source.exact(node) }.join("\n")

    # The definitions in the file that it depends on.
    def setup = @setup ||= own_setup + @shared_uses.definitions(self)

    # The same, without those of the places that run its shared group.
    def own_setup = @scoped.definitions

    # The same for any two examples with an equal setup.
    def setup_digest = @setup_digest ||= Digest::SHA256.hexdigest(own_setup.map(&:text).sort.join("\0"))

    private

    def left_out? = [*@groups, @call].map(&:left_out).inject(:merge).value?(true)

    def repeats = @repeats ||= Repeats.of(@call.block, @lists, helpers.map { |name| name.delete_prefix(".") })

    def words_of(names) = names.join(" ").downcase.scan(/[[:alnum:]]+/).to_set

    # The names in its own code.
    def uses = @uses ||= Names.in([@call.block])

    # The methods it calls that assert something.
    def helpers
      @helpers ||= uses & own_setup.select { |found| found.method? && found.assertions.positive? }.flat_map(&:names)
    end
  end
end
