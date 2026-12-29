# frozen_string_literal: true

require_relative "matching"

module SpecGuard
  class Diff
    # The examples that proved only clauses that are no longer active. That proof is no
    # longer owed, but the example can live on, for the clause that came instead or
    # without a tag, and then it must not get weaker unseen.
    class Ended
      # What is expected of such an example. It is told with the clause, whose notice a
      # person has to confirm anyway. Anything else gets a notice of its own.
      EXPECTED = %w[proof/removed proof/changed].freeze

      # What became of the examples of each clause, by its reference.
      attr_reader :details

      # `before` and `after` are projects.
      def initialize(before, after)
        @before = before
        @after = after
        @details = Hash.new { |_, _| [] }
      end

      # Each such example with what became of it. All the examples in its file are
      # matched together, so that it is not taken for one that was there before. `arrivals`
      # holds those that are new in their file, by digest.
      def pairs(arrivals)
        ended = @before.suite.examples.select { |example| ended?(example) }.group_by(&:path)
        ended.reject { |path, _| @after.suite.same?(@before.suite, path) }.flat_map do |path, was|
          now = examples(@after.suite, path)
          found = Matching.moved(Matching.alike(examples(@before.suite, path), now), arrivals)
          Matching.reworded(found, now).select { |old, _| was.any? { |example| example.equal?(old) } }
        end
      end

      # Puts what became of an example under each of its clauses that this change ended.
      # Returns whether it did.
      def told?(example, finding)
        return false unless EXPECTED.include?(finding.code)

        detail = Finding::Detail.new(text: "#{finding.path}:#{finding.line}: #{finding.message}")
        example.references.select { |reference| told_with?(reference) }
               .each { |reference| @details[reference] += [detail] }.any?
      end

      private

      def ended?(example)
        example.references.any? { |name| @before.clause(name) || @after.clause(name) } &&
          example.references.none? { |name| @after.active?(name) }
      end

      # A doc that cannot be read any more has no notice for each clause.
      def told_with?(reference)
        @before.active?(reference) && !@after.capability(reference.capability)&.unreadable?
      end

      def examples(suite, path) = suite.include?(path) ? suite.file(path).examples.reject(&:exempt?) : []
    end
  end
end
