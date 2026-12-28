# frozen_string_literal: true

module SpecGuard
  class Diff
    # Works out what each example became. The results are pairs of an old example
    # and the new one, or nil when it is gone.
    module Matching
      # How to tell, surest first: the same code, then the same name, then the same
      # body under a new name. A one-liner has no name, so it is known by its group.
      # The first tells two apart that differ only in a word that the change replaced.
      TRAITS = [%i[exact place], %i[digest place], %i[digest], %i[known_name place], %i[known_name], %i[body],
                %i[nameless_place]].freeze

      # Two examples whose names share more of their words than this are taken for one
      # that was reworded.
      LIKENESS = 0.5

      module_function

      # The pairs that share a trait.
      def alike(was, now)
        pairs = {}.compare_by_identity
        renamed = renames(was, now)
        TRAITS.each do |traits|
          free = (now - pairs.values).group_by { |new| values(new, traits) }.select { |sought, _| sought.all? }
          (was - pairs.keys).each do |old|
            new = take(free.fetch(values(old, traits), [])) { |other| stayed?(old, other, renamed) }
            pairs[old] = new if new
          end
        end
        was.map { |old| [old, pairs[old]] }
      end

      # Matches what is left by name, the most alike first, so that an example with new
      # words and new code reads as a change. The rest are gone: an example that has
      # little in common with an old one did not replace it.
      def reworded(pairs, now)
        found = {}.compare_by_identity
        likely(pairs.reject(&:last).map(&:first), now - pairs.map(&:last)).each do |old, new|
          found[old] = new unless found.key?(old) || found.value?(new)
        end
        pairs.map { |old, new| [old, new || found[old]] }
      end

      # Each old example with each new one that has a name like it, the most alike first.
      def likely(was, now)
        shares = was.product(now).map { |old, new| [likeness(old, new), old, new] }
        shares.select { |share, *| share > LIKENESS }.sort_by.with_index { |(share, *), at| [-share, at] }
              .map { |_, *pair| pair }
      end

      # The share of their words that two examples have in common. Their own names count
      # as well as the whole, or two in a group with a long name would always be alike.
      def likeness(old, new)
        return 0 if old.name.nil? || new.name.nil?

        [share(old.words, new.words), share(old.all_words, new.all_words)].min
      end

      def share(some, others) = (some & others).size.fdiv([(some | others).size, 1].max)

      # Looks for the missing ones in other files. `arrivals` holds the examples
      # that are new in their file, by digest. Each stands for one.
      def moved(pairs, arrivals)
        pairs.map do |old, new|
          [old, new || take(arrivals.fetch(old.digest, [])) do |other|
            other.path != old.path && same_setting?(old, other)
          end]
        end
      end

      # Many examples share a line such as `it { is_expected.to be_valid }`. The same
      # line in another group is the same example when its setup came along, when the
      # group itself was renamed, or when a group was put around it or taken away.
      def stayed?(old, new, renamed)
        same_setting?(old, new) || [old, new].all? { |example| renamed.include?(example.place) } ||
          old.place.first(new.place.size) == new.place || new.place.first(old.place.size) == old.place
      end

      # The groups that are there on one side only.
      def renames(was, now)
        old, new = [was, now].map { |list| list.to_set(&:place) }
        old ^ new
      end

      def same_setting?(old, new) = old.place == new.place || old.setup_digest == new.setup_digest

      # Takes the first one that will do off the list.
      def take(list, &)
        index = list.index(&)
        list.delete_at(index) if index
      end

      def values(example, traits) = traits.map { |trait| example.public_send(trait) }
    end
  end
end
