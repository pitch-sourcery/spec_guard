# frozen_string_literal: true

require_relative "spec_file"

module SpecGuard
  # The spec files of a project.
  class Suite
    INCLUSION = Regexp.union(Inclusion::ALL)
    FOCUS = /\b#{Regexp.union(RspecCall::FOCUSED)}\b/
    TAGGED = /\b(?:guard|intent)\b/

    # `paths` gives the new path of each file that a later change renamed. It is known
    # here by that one. `assertions` names those that only this project has.
    def initialize(root, directory, paths: {}, vocabulary: Vocabulary.none, assertions: [])
      @root = root
      @directory = directory
      @renamed = paths
      @origins = paths.invert
      @reading = { vocabulary: vocabulary, assertions: assertions }
      @files = {}
      @included = Hash.new { |included, name| included[name] = included?(name, Set.new) }
    end

    # The guarded examples.
    def examples = @examples ||= tagged_files.flat_map(&:examples).select(&:guarded?)

    # The rest, except for those marked `guard: false`.
    def unguarded
      @unguarded ||= paths.flat_map { |path| file(path).examples }.reject { |item| item.guarded? || item.exempt? }
    end

    # The tags that name a clause.
    def tags = @tags ||= tagged_files.flat_map(&:tags)

    def findings = tagged_files.flat_map(&:findings)

    # The examples proving each clause, keyed by its reference.
    def proofs
      @proofs ||= examples.each_with_object(Hash.new { |_, _| [] }) do |example, proofs|
        example.references.each { |reference| proofs[reference] += [example] }
      end
    end

    # Whether a file is part of both suites and reads the same.
    def same?(other, path)
      include?(path) && file(path).content == other.file(path)&.content
    end

    def include?(path) = (@known ||= paths.to_set).include?(path)

    # The name of a shared group around the example that nothing in the specs
    # folder includes, so that the example never runs. nil when there is none.
    def unused_group(example) = example.shared_groups.map(&:description).find { |name| !@included[name] }

    # nil when the file does not exist.
    def file(relative)
      @files.fetch(relative) do
        @files[relative] = (SpecFile.new(relative, read(relative), **@reading) if exist?(relative))
      end
    rescue SystemStackError
      raise Error, "#{relative} is nested too deeply to read"
    end

    # The examples and groups marked to run without the rest.
    def focused
      paths.select { |path| FOCUS.match?(read(path).scrub) }
           .flat_map { |path| file(path).calls.select(&:focused?).map { |call| [path, call] } }
    end

    private

    # Whether a spec runs the shared group, itself or through another one. `seen`
    # holds the groups that were looked at on the way.
    def included?(name, seen)
      return false unless seen.add?(name)

      files_that_may_include(name).any? do |path|
        file(path).uses(name).any? { |use| use.within.nil? || included?(use.within, seen) }
      end
    end

    # Support files include groups as well. A project can add its own way to do so,
    # which has to name the group.
    def files_that_may_include(name)
      @including, @others = ruby.partition { |_, text| INCLUSION.match?(text) }.map(&:to_h) if @including.nil?
      @including.each_key.lazy + @others.each_key.lazy.select { |path| @others[path].include?(name) }
    end

    # Every Ruby file in the folder, with its text.
    def ruby = @ruby ||= list("**/*.rb").to_h { |path| [path, read(path).scrub] }

    # Most spec files carry no tag, so only the ones that mention one are parsed.
    def tagged_files
      @tagged_files ||= paths.select { |path| TAGGED.match?(read(path).scrub) }.map { |path| file(path) }
    end

    def paths = @paths ||= list("**/*_spec.rb")

    def list(pattern)
      Dir.glob(pattern, base: File.join(@root, @directory)).map { |name| File.join(@directory, name) }
         .select { |path| File.file?(File.join(@root, path)) }.map { |path| @renamed.fetch(path, path) }
    end

    # An old path stands for nothing any more, unless another file took it.
    def exist?(path)
      (@origins.key?(path) || !@renamed.key?(path)) && File.file?(File.join(@root, origin(path)))
    end

    def read(path) = File.read(File.join(@root, origin(path)), encoding: "UTF-8")

    def origin(path) = @origins.fetch(path, path)
  end
end
