# frozen_string_literal: true

require_relative "vocabulary"

module SpecGuard
  # The spec files that a change gave a new name, and the words it replaced in them.
  # `scoring_spec.rb` that became `selection_spec.rb` says that "scoring" is now
  # "selection".
  class Renames
    # Two files that have this share of their lines in common, once the word is
    # replaced, are taken for one.
    LIKENESS = 0.5

    # The new path of each file, by its old one.
    attr_reader :paths

    # `renamed` maps old paths to new ones. `gone` and `added` are the files that git did
    # not see as a pair. It compares lines, and the new word can be on most of them.
    # `was` and `now` read a file on each side.
    def initialize(renamed: {}, gone: [], added: [], was: nil, now: nil)
      @was = was
      @now = now
      @paths = with_alike(renamed, gone, added)
      vocabulary = Renames.vocabulary(@paths)
      (gone - @paths.keys).each do |path|
        translated = vocabulary.translate(path)
        @paths[path] = translated if (added - @paths.values).include?(translated)
      end
    end

    # The words in the names that were replaced.
    def vocabulary = @vocabulary ||= Renames.vocabulary(paths)

    def path(old) = paths.fetch(old, old)

    # One word can have become two. Then the one that most names have is taken.
    def self.vocabulary(paths)
      pairs = paths.flat_map { |old, new| replaced(old, new) }.tally.sort_by { |_, times| -times }
      Vocabulary.new(pairs.each_with_object({}) { |((old, new), _), words| words[old] ||= new })
    end

    # A folder or file that has another name on each side, without the parts that
    # stayed. A file that only moved replaced no word.
    def self.replaced(old, new)
      was, now = [old, new].map { |path| path.delete_suffix(".rb").delete_suffix("_spec").split("/") }
      return [] unless was.size == now.size

      was.zip(now).filter_map { |one, other| different(one.split("_"), other.split("_")) if one != other }
    end

    def self.different(one, other)
      2.times do
        one, other = drop_shared(one, other).map(&:reverse)
      end
      [one, other].map { |parts| parts.map(&:downcase) } unless one.empty? || other.empty?
    end

    def self.drop_shared(one, other)
      same = one.zip(other).take_while { |a, b| a == b }.size
      [one.drop(same), other.drop(same)]
    end

    private_class_method :different, :drop_shared

    private

    # Pairs what git left, the most alike first.
    def with_alike(renamed, gone, added)
      shares = gone.product(added).filter_map { |old, new| [likeness(old, new), old, new] if one_word?(old, new) }
      shares.select { |share, *| share >= LIKENESS }.sort_by { |share, *paths| [-share, paths] }
            .each_with_object(renamed.dup) do |(_, old, new), pairs|
        pairs[old] = new unless pairs.key?(old) || pairs.value?(new)
      end
    end

    def one_word?(old, new) = Renames.replaced(old, new).uniq.one?

    def likeness(old, new)
      was = lines(Renames.vocabulary({ old => new }).translate(@was.call(old)))
      now = lines(@now.call(new))
      shared = was.sum { |line, times| [times, now.fetch(line, 0)].min }
      shared.fdiv([was.values.sum, now.values.sum, 1].max)
    end

    def lines(text) = text.lines.map(&:strip).reject(&:empty?).tally
  end
end
