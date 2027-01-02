# frozen_string_literal: true

module AcceptanceKit
  # Emits lifecycle events for cached Git objects and worktrees.
  class RepositoryCacheProgress
    def initialize(reporter)
      @reporter = reporter
    end

    def cache_miss(path)
      event("repository.cache.miss", "Creating bare repository cache", path: path)
    end

    def cache_hit(path)
      event("repository.cache.hit", "Reusing cached bare repository", path: path)
    end

    def object_hit(revision)
      event(
        "repository.object.hit", "Pinned commit already exists in cache",
        revision: revision
      )
    end

    def fetch_started(revision)
      event(
        "repository.fetch.started", "Fetching pinned Git commit",
        revision: revision
      )
    end

    def worktree_started(path, revision)
      event(
        "repository.worktree.started", "Creating detached pinned worktree",
        revision: revision, path: path
      )
    end

    def worktree_finished(path, revision)
      event(
        "repository.worktree.finished", "Pinned worktree ready",
        revision: revision, path: path
      )
    end

    private

    def event(name, message, **fields)
      @reporter&.event(name, message, **fields)
    end
  end
end
