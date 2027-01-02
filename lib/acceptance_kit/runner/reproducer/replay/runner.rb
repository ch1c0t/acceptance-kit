# frozen_string_literal: true

require "open3"
require "rubygems/version"
require_relative "workspace"
require_relative "proof_runner"

module AcceptanceKit
  # Checks compatibility, checks out pinned sources, and delegates proof replay.
  class ReproductionRunner
    def initialize(descriptor, proof_id: nil)
      @config = ReproductionDescriptor.validate(descriptor)
      @proof_id = proof_id
    end

    def call
      verify_runtime
      workspace = ReproductionWorkspace.new
      announce(workspace)
      checkout_repositories(workspace)
      ReproductionProofRunner.new(@config, workspace, @proof_id).call
    end

    private

    def verify_runtime
      expected = @config.fetch("expected_ruby")
      raise Error, "Expected Ruby #{expected}; found #{RUBY_VERSION}" unless
        expected == RUBY_VERSION

      minimum = Gem::Version.new(@config.fetch("minimum_gem_version"))
      installed = Gem::Version.new(VERSION)
      raise Error, "Install acceptance-kit >= #{minimum}" if installed < minimum

      verify_git
    end

    def verify_git
      _output, _error, status = Open3.capture3("git", "--version")
      raise Error, "Git is required for RED reproduction" unless status.success?
    end

    def announce(workspace)
      puts "Reproduction workspace: #{workspace.path}"
      puts "Repository cache: #{File.join(workspace.cache_home, "repositories")}"
      puts "Pinned Acceptance Kit: #{@config.fetch("kit_sha")}"
      puts "Pinned suite head: #{@config.fetch("head_sha")}"
    end

    def checkout_repositories(workspace)
      cache = RepositoryCache.new(
        cache_root: workspace.cache_home, state_root: workspace.state_home
      )
      cache.checkout(kit_request(workspace.path))
      cache.checkout(suite_request(workspace.path))
    end

    def kit_request(workspace)
      RepositoryCache::Request.new(
        role: "kit", url: @config.fetch("kit_url"),
        revision: @config.fetch("kit_sha"),
        workspace: workspace, name: "acceptance-kit"
      )
    end

    def suite_request(workspace)
      RepositoryCache::Request.new(
        role: "suites", url: @config.fetch("suite_url"),
        revision: @config.fetch("head_sha"),
        revisions: [@config.fetch("base_sha")],
        workspace: workspace, name: "acceptance-suite"
      )
    end
  end
end
