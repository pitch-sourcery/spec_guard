# frozen_string_literal: true

require "prism"

module SpecGuard
  # Where the tags of one example or group are written, each with the comma that joins
  # it to the rest. Without these pieces, the call reads as it did before `tag`.
  class WrittenTags
    def initialize(call)
      @node = call.node
      @tags = call.tags.map(&:node)
      @rest = call.untagged_arguments
    end

    def ranges
      return [] if @tags.empty?
      return [whole_list] if @rest.all?(Prism::NilNode)

      arguments = @node.arguments.arguments
      [arguments, *arguments.filter_map { |argument| elements(argument) }].flat_map { |items| tags_in(items) }
    end

    private

    # `it { … }` gets its tag as `it(nil, guard: true) { … }`.
    def whole_list
      last = @node.closing_loc || @node.arguments.location
      @node.message_loc.end_offset...last.end_offset
    end

    # What is in an argument with options, unless all of it goes.
    def elements(argument) = options?(argument) && !tag?(argument) ? argument.elements : nil

    def options?(argument) = argument.is_a?(Prism::KeywordHashNode) || argument.is_a?(Prism::HashNode)

    def tag?(item)
      @tags.include?(item) || (options?(item) && item.elements.any? && (item.elements - @tags).empty?)
    end

    # A tag goes with the comma before it, or with the one after it when only tags come
    # before it.
    def tags_in(items)
      first = items.index { |item| !tag?(item) }
      items.each_index.select { |index| tag?(items[index]) }.map do |index|
        next start(items[index])...start(items[index + 1]) if index < first

        finish(items[index - 1])...finish(items[index])
      end
    end

    def start(item) = item.location.start_offset

    def finish(item) = item.location.end_offset
  end
end
