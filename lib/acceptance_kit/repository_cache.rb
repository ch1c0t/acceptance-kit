# frozen_string_literal: true

require "digest"
require "fileutils"
require "open3"
require "uri"

module AcceptanceKit
  # Maintains bare Git repositories and creates isolated detached worktrees.
  class RepositoryCache
    ROLES = %w[suites implementations kit].freeze
    FORMATS = %w[sha1 sha256].freeze

    attr_reader :state_root

    def initialize(cache_root: nil, state_root: nil)
      @repositories_root = repository_root(cache_root)
      @state_root = state_root_path(state_root)
    end

    def checkout(role:, url:, revision:, workspace:, name:,
                 revisions: [], refspecs: [], expected_refs: {})
      format = object_format(revision)
      validate_inputs(role, url, revision, revisions, format)
      path = worktree_path(workspace, name)
      repository = repository_path(role, url, format)
      FileUtils.mkdir_p(File.dirname(repository))
      with_lock(repository) do
        ensure_repository(repository, url, format)
        fetch_refspecs(repository, refspecs)
        fetch_revisions(repository, [revision, *revisions])
        verify_refs(repository, expected_refs)
        add_worktree(repository, path, revision)
      end
      path
    end

    def repository_path(role, url, format)
      raise Error, "invalid repository cache role" unless ROLES.include?(role)
      raise Error, "unsupported Git object format" unless
        FORMATS.include?(format)

      identity = remote_path(url)
      segments = identity[1...-1]
      File.join(@repositories_root, role, identity.first,
                *segments, "#{identity.last}.#{format}.git")
    end

    private

    def repository_root(value)
      return File.join(File.expand_path(value), "repositories") if value

      custom = ENV["ACCEPTANCE_KIT_CACHE_HOME"]
      return File.join(File.expand_path(custom), "repositories") if custom

      home = ENV["XDG_CACHE_HOME"] || File.join(Dir.home, ".cache")
      File.join(File.expand_path(home), "acceptance-kit", "repositories")
    end

    def state_root_path(value)
      custom = value || ENV["ACCEPTANCE_KIT_STATE_HOME"]
      return File.expand_path(custom) if custom

      home = ENV["XDG_STATE_HOME"] || File.join(Dir.home, ".local", "state")
      File.join(File.expand_path(home), "acceptance-kit")
    end

    def validate_inputs(role, url, revision, revisions, format)
      raise Error, "invalid repository cache role" unless ROLES.include?(role)
      Validation.string(url, "repository URL")
      Validation.revision(revision, "repository revision")
      raise Error, "unsupported Git object format" unless
        FORMATS.include?(format)
      revisions.each { |sha| Validation.revision(sha, "repository revision") }
      pins = [revision, *revisions]
      raise Error, "repository revisions use different Git formats" unless
        pins.all? { |sha| object_format(sha) == format }
    end

    def worktree_path(workspace, name)
      root = File.expand_path(workspace)
      path = File.expand_path(name, root)
      raise Error, "worktree path escapes its workspace" unless
        path.start_with?(root + File::SEPARATOR)
      raise Error, "worktree already exists: #{path}" if
        File.exist?(path) || File.symlink?(path)

      path
    end

    def object_format(revision)
      Validation.revision(revision, "repository revision")
      case revision.length
      when 40 then "sha1"
      when 64 then "sha256"
      else raise Error, "repository revision must be a full SHA"
      end
    end

    def remote_path(url)
      Validation.string(url, "repository URL")
      scp = /\A(?:[^@\/]+@)?([^:\/]+):(.+)\z/.match(url)
      return remote_segments(scp[1], scp[2]) if scp && !url.include?("://")

      uri = URI.parse(url)
      if uri.scheme == "file"
        return ["local", Digest::SHA256.hexdigest(url)]
      end
      valid = %w[https http ssh git].include?(uri.scheme) && uri.host
      valid &&= uri.userinfo.nil? && uri.query.nil? && uri.fragment.nil?
      raise Error, "invalid repository URL" unless valid

      remote_segments(uri.host, uri.path)
    rescue URI::InvalidURIError
      raise Error, "invalid repository URL"
    end

    def remote_segments(host, path)
      parts = path.split("/").reject(&:empty?)
      parts[-1] = parts.last.sub(/\.git\z/, "") unless parts.empty?
      raise Error, "repository URL has no repository path" if parts.empty?
      [safe_segment(host.downcase), *parts.map { |part| safe_segment(part) }]
    end

    def safe_segment(value)
      segment = value.gsub(/[^A-Za-z0-9._-]/, "-")
      raise Error, "invalid repository URL path" if
        segment.empty? || %w[. ..].include?(segment)
      segment
    end

    def with_lock(repository)
      File.open("#{repository}.lock", File::RDWR | File::CREAT, 0o600) do |file|
        file.flock(File::LOCK_EX)
        yield
      end
    end

    def ensure_repository(repository, url, format)
      unless File.exist?(repository) || File.symlink?(repository)
        git("init", "--bare", "--object-format=#{format}", repository)
        git("--git-dir=#{repository}", "remote", "add", "origin", url)
        return
      end
      valid = File.directory?(repository) && !File.symlink?(repository)
      raise Error, "repository cache is not a directory" unless valid

      actual = git("--git-dir=#{repository}", "rev-parse",
                   "--show-object-format")
      raise Error, "cached Git object format differs" unless actual == format
      remote = git("--git-dir=#{repository}", "remote", "get-url", "origin")
      raise Error, "cached repository remote differs" unless remote == url
    end

    def fetch_refspecs(repository, refspecs)
      refspecs.each do |refspec|
        valid = refspec.is_a?(String) && refspec.start_with?("+refs/")
        valid &&= refspec.include?(":refs/")
        raise Error, "invalid repository refspec" unless valid
      end
      return if refspecs.empty?

      git("--git-dir=#{repository}", "fetch", "--no-tags", "origin",
          *refspecs)
    end

    def fetch_revisions(repository, revisions)
      revisions.uniq.each do |sha|
        unless commit_present?(repository, sha)
          git("--git-dir=#{repository}", "fetch", "--no-tags", "origin", sha)
        end
        raise Error, "fetched revision is not a commit: #{sha}" unless
          commit_present?(repository, sha)
        git("--git-dir=#{repository}", "update-ref",
            "refs/acceptance-kit/revisions/#{sha}", sha)
      end
    end

    def commit_present?(repository, revision)
      _out, _err, status = Open3.capture3(
        "git", "--git-dir=#{repository}", "cat-file", "-e",
        "#{revision}^{commit}"
      )
      status.success?
    end

    def verify_refs(repository, expected_refs)
      expected_refs.each do |ref, sha|
        valid = ref.is_a?(String) &&
                ref.match?(%r{\Arefs/[A-Za-z0-9._/-]+\z})
        raise Error, "invalid cached reference" unless valid
        Validation.revision(sha, "expected reference revision")
        actual = git("--git-dir=#{repository}", "rev-parse",
                     "--verify", "#{ref}^{commit}")
        raise Error, "cached reference differs: #{ref}" unless actual == sha
      end
    end

    def add_worktree(repository, path, revision)
      FileUtils.mkdir_p(File.dirname(path))
      git("--git-dir=#{repository}", "worktree", "add", "--detach",
          path, revision)
    end

    def git(*args)
      output, error, status = Open3.capture3("git", *args)
      return output.strip if status.success?

      tail = (output + error).lines.last(12).join
      raise Error, "git #{args.join(" ")} failed\n#{tail}"
    end
  end
end
