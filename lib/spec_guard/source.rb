# frozen_string_literal: true

require "prism"
require_relative "vocabulary"
require_relative "written_tags"

module SpecGuard
  # A Ruby file that can be compared piece by piece. Two pieces are equal when
  # they hold the same tokens in the same statements, so comments, blank lines,
  # line breaks and indentation make no difference. Nor do the words that a change
  # replaced, except in the `exact` text. The tags of examples and groups are left out
  # too, and so are the examples in the block of a call that runs a shared group.
  class Source
    NOISE = %i[COMMENT EMBDOC_BEGIN EMBDOC_LINE EMBDOC_END NEWLINE IGNORED_NEWLINE SEMICOLON EOF
               WORDS_SEP_IMPLICIT].freeze

    HEREDOCS = { HEREDOC_START: 1, HEREDOC_END: -1 }.freeze

    # Collects where each statement starts, to tell `a; b` from `a b`, and the tags and
    # examples that stand apart from the code around them.
    class Statements < Prism::Visitor
      attr_reader :starts, :apart

      def initialize
        super
        @starts = {}
        @apart = []
      end

      def visit_call_node(node)
        RspecCall.examples_in(node).each do |found|
          @apart << (found.location.start_offset...found.location.end_offset)
        end
        call = RspecCall.from(node)
        @apart.concat(WrittenTags.new(call).ranges) if call
        super
      end

      def visit_statements_node(node)
        node.body.each { |statement| @starts[statement.location.start_offset] = true }
        super
      end
    end

    attr_reader :root, :error_line

    def initialize(source, vocabulary: Vocabulary.none)
      @source = source.b
      @vocabulary = vocabulary
      parsed = Prism.parse(source)
      @error_line = parsed.errors.first&.location&.start_line
      @root = parsed.value
    end

    def valid? = error_line.nil?

    # The tokens of a node. Of a block, those after its `do` or `{` and before its
    # `end` or `}`, so that both ways to write one are equal.
    def text(node) = @vocabulary.canonical(exact(node))

    def exact(node)
      if node.is_a?(Prism::BlockNode)
        return between(node.opening_loc.end_offset, node.closing_loc.start_offset, node.location.start_line)
      end

      between(node.location.start_offset, node.location.end_offset, node.location.start_line)
    end

    private

    def between(from, to, line)
      indent = lines[line - 1].to_s[/\A[ \t]*/]
      words = []
      apart = apart(from...to)
      depth = 0
      (index_from(from)...tokens.size).each do |index|
        token = tokens[index]
        break if token.location.start_offset >= to && depth.zero?

        depth += HEREDOCS.fetch(token.type, 0)
        words << word(token, indent) unless noise?(token, apart)
      end
      words.join(" ")
    end

    def noise?(token, apart)
      NOISE.include?(token.type) || apart.any? { |range| range.cover?(token.location.start_offset) }
    end

    # The tags and examples in this piece that are no part of it.
    def apart(piece) = statements.apart.select { |range| piece != range && piece.cover?(range) }

    def lines = @lines ||= @source.lines

    # In the order they are read, so what a heredoc holds follows its opening.
    def tokens = @tokens ||= Prism.lex(@source).value.map(&:first)

    # The tokens outside heredocs are in order, so they can be searched.
    def index_from(offset)
      @plain ||= begin
        depth = 0
        tokens.each_index.select do |index|
          outside = depth.zero?
          depth += HEREDOCS.fetch(tokens[index].type, 0)
          outside
        end
      end
      @plain.bsearch { |index| tokens[index].location.start_offset >= offset } || tokens.size
    end

    def word(token, indent)
      start = token.location.start_offset
      "#{';' if statement?(start)}#{token.type}:#{value(token, start, indent)}"
    end

    def value(token, start, indent)
      case token.type
      when :HEREDOC_END then token.value.strip
      when :WORDS_SEP then " "
      when :STRING_CONTENT
        text = token.value.b.gsub("\r\n", "\n").gsub("\n#{indent}", "\n")
        start.zero? || @source.getbyte(start - 1) == 10 ? text.delete_prefix(indent) : text
      else token.value.b
      end
    end

    def statement?(offset) = statements.starts.key?(offset)

    def statements = @statements ||= Statements.new.tap { |visitor| root.accept(visitor) }
  end
end
