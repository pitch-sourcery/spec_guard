# frozen_string_literal: true

require_relative "git"
require_relative "renames"

module SpecGuard
  # The project as it stood at an earlier commit.
  class Baseline
    attr_reader :commit

    def initialize(project, commit, git: Git.new(project.root))
      @project = project
      @commit = commit
      @git = git
    end

    # Yields the project, checked out in a temporary directory, with what happened to the
    # names of its spec files since. There, they have the names that they have now.
    def open
      @git.checkout(commit, [config.docs, config.specs]) do |root|
        renames = renames(root)
        yield Project.new(root, config: config, paths: renames.paths, vocabulary: renames.vocabulary), renames
      end
    end

    # One capability doc, or nil when there was none.
    def capability(name)
      path = File.join(config.docs, "#{name}.md")
      source = @git.file(commit, path)
      source && Capability.new(path, source)
    end

    # The settings of today, with the folders, the `all` and the assertions of then, so
    # that new settings cannot put anything out of sight. A folder that did not exist
    # then is looked for where it is now.
    def config
      @config ||= begin
        folders = %i[docs specs].to_h { |key| [key, settings.public_send(key)] }
                                .select { |_, folder| @git.folder?(commit, folder) }
        assertions = settings.assertions | @project.config.assertions
        @project.config.with(**folders, all: settings.all, assertions: assertions)
      end
    end

    private

    def renames(root)
      was, now = [root, @project.root].map do |folder|
        ->(path) { File.read(File.join(folder, path), encoding: "UTF-8").scrub }
      end
      Renames.new(**@git.renames(commit, [config.specs, @project.config.specs].uniq), was: was, now: now)
    end

    def settings
      @settings ||= Config.parse(@git.file(commit, Config::FILE) || "")
    rescue Error
      @settings = Config.new
    end
  end
end
