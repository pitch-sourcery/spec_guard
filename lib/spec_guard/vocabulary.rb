# frozen_string_literal: true

module SpecGuard
  # The words that a change replaced everywhere, such as "brief" by "proposal". It
  # makes code that differs in nothing else equal.
  class Vocabulary
    # How a word of one or more parts is written, and what must not stand next to it:
    # `brief` is not a word in `debriefed`.
    STYLES = [
      [->(parts) { parts.join("_") }, "a-z"],
      [->(parts) { parts.join(" ") }, "a-z"],
      [->(parts) { parts.join("-") }, "a-z"],
      [->(parts) { parts.map(&:capitalize).join }, nil],
      [->(parts) { parts.join(" ").capitalize }, nil],
      [->(parts) { parts.join("_").upcase }, "A-Z"]
    ].freeze

    # For a change that replaced none.
    def self.none = @none ||= new({})

    # `words` maps each old word to the new one, both as a list of lower-case parts.
    attr_reader :words

    def initialize(words)
      @words = words
      @new = {}
      @before = {}
      words.each { |old, new| add(old, new) }
    end

    # The same text for any two that differ only in these words.
    def canonical(text)
      return text if text.nil? || @new.empty?

      text.gsub(pattern) { |word| last(word) }
    end

    # The text as it would read with the new words.
    def translate(text) = @new.empty? ? text : text.gsub(pattern) { |word| @new.fetch(word, word) }

    # Whether the first text became the second by new words alone. The other way
    # around, an old word came back, which is not part of the change.
    def explains?(was, now)
      return was == now if was == now || @new.empty? || canonical(was) != canonical(now)

      old, new = [was, now].map { |text| text.scan(pattern) }
      old.size == new.size && old.zip(new).all? { |one, other| one == other || @new[one] == other }
    end

    private

    def add(old, new)
      STYLES.each do |style, letters|
        was, now = [old, new].map { |parts| style.call(parts) }
        @new[was] ||= now
        [was, now].each { |word| @before[word] ||= letters }
      end
    end

    # Where the changes to a word end. Words that changed places share the first one.
    def last(word)
      seen = [word]
      while (word = @new[word])
        return seen.min if seen.include?(word)

        seen << word
      end
      seen.last
    end

    def pattern
      @pattern ||= Regexp.union(@before.sort_by { |word, _| -word.size }.map do |word, letters|
        Regexp.new("#{"(?<![#{letters}])" if letters}#{Regexp.escape(word)}(?![#{letters || 'a-z'}])")
      end)
    end
  end
end
