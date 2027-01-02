# frozen_string_literal: true

require_relative "repository_cache/path"
require_relative "repository_cache/bare_repository"

module AcceptanceKit
  # Maintains role-separated bare repositories and isolated worktrees.
  class RepositoryCache
    ROLES = %w[suites implementations kit].freeze
    FORMATS = %w[sha1 sha256].freeze

    Request = Struct.new(
      :role, :url, :revision, :workspace, :name,
      :revisions, :refspecs, :expected_refs, keyword_init: true
    )

    attr_reader :state_root

    def initialize(cache_root: nil, state_root: nil, progress: nil)
      @repositories_root = repository_root(cache_root)
      @state_root = state_root_path(state_root)
      @paths = RepositoryCachePath.new(@repositories_root)
      @progress = progress
    end

    def checkout(request)
      format = object_format(request.revision)
      validate(request, format)
      path = worktree_path(request.workspace, request.name)
      checkout_repository(request, format, path)
      path
    end

    def repository_path(role, url, format)
      raise Error, "invalid repository cache role" unless ROLES.include?(role)

      raise Error, "unsupported Git object format" unless
        FORMATS.include?(format)

      @paths.call(role, url, format)
    end

    private

    def checkout_repository(request, format, path)
      repository = repository_path(request.role, request.url, format)
      report_checkout_started(request)
      checkout_bare_repository(repository, request, format, path)
      report_checkout_finished(request, path)
    end

    def report_checkout_started(request)
      @progress&.event(
        "repository.checkout.started", "Checking out pinned " \
        "#{request.role} revision",
        role: request.role, revision: request.revision
      )
    end

    def report_checkout_finished(request, path)
      @progress&.event(
        "repository.checkout.finished", "Pinned repository checkout ready",
        role: request.role, revision: request.revision, path: path
      )
    end

    def checkout_bare_repository(repository, request, format, path)
      BareRepository.new(
        repository, request.url, format, progress: @progress
      ).checkout(
        revision: request.revision, revisions: request.revisions || [],
        refspecs: request.refspecs || [],
        expected_refs: request.expected_refs || {}, worktree: path
      )
    end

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

    def validate(request, format)
      raise Error, "invalid repository cache role" unless
        ROLES.include?(request.role)

      raise Error, "unsupported Git object format" unless
        FORMATS.include?(format)

      pins = [request.revision, *(request.revisions || [])]
      pins.each { |sha| Validation.revision(sha, "repository revision") }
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
      return "sha1" if revision.length == 40
      return "sha256" if revision.length == 64

      raise Error, "repository revision must be a full SHA"
    end
  end
end
