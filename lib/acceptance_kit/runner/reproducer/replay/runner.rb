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
      workspace = ReproductionWorkspace.new
      prepare_progress(workspace)
      replay(workspace)
    rescue StandardError => error
      report_error(error)
      raise
    ensure
      print_progress_path(workspace)
    end

    private

    def prepare_progress(workspace)
      @progress = ProgressReporter.new(
        log_path: File.join(workspace.path, "progress.jsonl")
      )
      @progress.event(
        "runtime.check.started", "Checking the pinned runtime requirements",
        expected_ruby: @config.fetch("expected_ruby"),
        minimum_gem_version: @config.fetch("minimum_gem_version")
      )
    end

    def replay(workspace)
      git_version = verify_runtime
      announce(workspace, git_version)
      checkout_repositories(workspace)
      run_proof(workspace)
    end

    def run_proof(workspace)
      status = ReproductionProofRunner.new(
        @config, workspace, @proof_id, progress: @progress
      ).call
      @progress.event(
        "reproduction.finished", "Pinned proof replay finished",
        exit_code: status
      )
      status
    end

    def report_error(error)
      @progress&.event(
        "reproduction.infrastructure_error",
        "Replay stopped before a verified result",
        error_class: error.class.name
      )
    end

    def print_progress_path(workspace)
      return unless workspace

      path = File.join(workspace.path, "progress.jsonl")
      puts "Progress events: #{path}" if File.file?(path)
    end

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
      output, _error, status = Open3.capture3("git", "--version")
      raise Error, "Git is required for RED reproduction" unless status.success?

      output.strip
    end

    def announce(workspace, git_version)
      report_reproduction(workspace, git_version)
      print_reproduction(workspace)
    end

    def report_reproduction(workspace, git_version)
      @progress.event(
        "reproduction.started", "Starting pinned RED reproduction",
        ruby_version: RUBY_VERSION, acceptance_kit_version: VERSION,
        git_version: git_version, workspace: workspace.path,
        cache: File.join(workspace.cache_home, "repositories"),
        state: workspace.state_home, proof_id: @proof_id,
        suite_base: @config.fetch("base_sha"),
        suite_head: @config.fetch("head_sha"),
        kit_revision: @config.fetch("kit_sha")
      )
    end

    def print_reproduction(workspace)
      puts "Reproduction workspace: #{workspace.path}"
      puts "Repository cache: #{File.join(workspace.cache_home, "repositories")}"
      puts "Pinned Acceptance Kit: #{@config.fetch("kit_sha")}"
      puts "Pinned suite head: #{@config.fetch("head_sha")}"
    end

    def checkout_repositories(workspace)
      cache = RepositoryCache.new(
        cache_root: workspace.cache_home, state_root: workspace.state_home,
        progress: @progress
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
