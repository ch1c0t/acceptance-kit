# frozen_string_literal: true

require "fileutils"
require_relative "git"

module AcceptanceKit
  # Serializes Git access to one bare repository and creates worktrees.
  class BareRepository
    def initialize(path, url, format, progress: nil)
      @path = path
      @url = url
      @format = format
      @progress = progress
      @git = RepositoryCacheGit.new(path)
    end

    def checkout(revision:, revisions:, refspecs:, expected_refs:, worktree:)
      FileUtils.mkdir_p(File.dirname(@path))
      with_lock do
        ensure_repository
        fetch_refs(refspecs)
        fetch_revisions([revision, *revisions])
        verify_refs(expected_refs)
        add_worktree(worktree, revision)
      end
    end

    private

    def with_lock
      File.open("#{@path}.lock", File::RDWR | File::CREAT, 0o600) do |file|
        file.flock(File::LOCK_EX)
        yield
      end
    end

    def ensure_repository
      unless File.exist?(@path) || File.symlink?(@path)
        @progress&.event(
          "repository.cache.miss", "Creating bare repository cache",
          path: @path
        )
        return initialize_repository
      end

      @progress&.event(
        "repository.cache.hit", "Reusing cached bare repository",
        path: @path
      )
      verify_directory
      verify_format
      verify_remote
    end

    def initialize_repository
      RepositoryCacheGit.new.run(
        "init", "--bare", "--object-format=#{@format}", @path
      )
      @git.run("remote", "add", "origin", @url)
    end

    def verify_directory
      valid = File.directory?(@path) && !File.symlink?(@path)
      raise Error, "repository cache is not a directory" unless valid
    end

    def verify_format
      actual = @git.run("rev-parse", "--show-object-format")
      raise Error, "cached Git object format differs" unless actual == @format
    end

    def verify_remote
      actual = @git.run("remote", "get-url", "origin")
      raise Error, "cached repository remote differs" unless actual == @url
    end

    def fetch_refs(refspecs)
      refspecs.each { |refspec| validate_refspec(refspec) }
      return if refspecs.empty?

      @git.run("fetch", "--no-tags", "origin", *refspecs)
    end

    def validate_refspec(refspec)
      valid = refspec.is_a?(String) && refspec.start_with?("+refs/")
      valid &&= refspec.include?(":refs/")
      raise Error, "invalid repository refspec" unless valid
    end

    def fetch_revisions(revisions)
      revisions.uniq.each { |sha| fetch_revision(sha) }
    end

    def fetch_revision(sha)
      if @git.commit?(sha)
        @progress&.event(
          "repository.object.hit", "Pinned commit already exists in cache",
          revision: sha
        )
      else
        @progress&.event(
          "repository.fetch.started", "Fetching pinned Git commit",
          revision: sha
        )
        @git.run("fetch", "--no-tags", "origin", sha)
      end
      raise Error, "fetched revision is not a commit: #{sha}" unless
        @git.commit?(sha)

      @git.run("update-ref", "refs/acceptance-kit/revisions/#{sha}", sha)
    end

    def verify_refs(refs)
      refs.each { |ref, sha| verify_ref(ref, sha) }
    end

    def verify_ref(ref, sha)
      valid = ref.is_a?(String) &&
              ref.match?(%r{\Arefs/[A-Za-z0-9._/-]+\z})
      raise Error, "invalid cached reference" unless valid

      Validation.revision(sha, "expected reference revision")
      actual = @git.run("rev-parse", "--verify", "#{ref}^{commit}")
      return if actual == sha

      raise Error, ref_mismatch_message(ref, sha, actual)
    end

    def ref_mismatch_message(ref, expected, actual)
      prefix = "PR head changed: expected #{expected}, found #{actual}"
      return prefix if ref.start_with?("refs/acceptance-kit/pull-requests/")

      "cached reference differs: #{ref}"
    end

    def add_worktree(path, revision)
      FileUtils.mkdir_p(File.dirname(path))
      @progress&.event(
        "repository.worktree.started", "Creating detached pinned worktree",
        revision: revision, path: path
      )
      @git.run("worktree", "add", "--detach", path, revision)
      @progress&.event(
        "repository.worktree.finished", "Pinned worktree ready",
        revision: revision, path: path
      )
    end
  end
end
