# frozen_string_literal: true

module AcceptanceKit
  # Builds pinned Kit and suite checkout requests for a replay workspace.
  class ReproductionRepositoryCheckout
    def initialize(config, workspace, progress)
      @config = config
      @workspace = workspace
      @progress = progress
    end

    def call
      cache = RepositoryCache.new(
        cache_root: @workspace.cache_home,
        state_root: @workspace.state_home, progress: @progress
      )
      cache.checkout(kit_request)
      cache.checkout(suite_request)
    end

    private

    def kit_request
      RepositoryCache::Request.new(
        role: "kit", url: @config.fetch("kit_url"),
        revision: @config.fetch("kit_sha"),
        workspace: @workspace.path, name: "acceptance-kit"
      )
    end

    def suite_request
      RepositoryCache::Request.new(
        role: "suites", url: @config.fetch("suite_url"),
        revision: @config.fetch("head_sha"),
        revisions: [@config.fetch("base_sha")],
        workspace: @workspace.path, name: "acceptance-suite"
      )
    end
  end
end
