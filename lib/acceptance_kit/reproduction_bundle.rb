# frozen_string_literal: true

require "fileutils"
require "rbconfig"
require "tmpdir"
require_relative "reproduction_bundle/validator"
require_relative "reproduction_bundle/comparison"

module AcceptanceKit
  # Replays a validated RED proof artifact and compares the new evidence.
  class ReproductionBundle
    Context = Struct.new(
      :evidence, :proofs, :script, :pull_request, keyword_init: true
    )

    def initialize(directory, proof_id = nil,
                   repository_cache: RepositoryCache.new)
      @directory = File.expand_path(directory)
      @proof_id = proof_id
      @repository_cache = repository_cache
    end

    def validate
      ReproductionBundleValidator.new(@directory, @proof_id).call
    end

    def call
      context = validate
      workspace = create_workspace
      start_progress(context, workspace)
      replay(context, workspace)
      0
    ensure
      announce_workspace(workspace) if workspace
    end

    private

    def start_progress(context, workspace)
      @progress = ProgressReporter.new(log_path: progress_path(workspace))
      @progress.event(
        "bundle.validated", "Validated archived RED evidence and launcher",
        proof_ids: context.proofs.map { |proof| proof.fetch("id") }
      )
    end

    def create_workspace
      root = File.join(@repository_cache.state_root, "reproductions")
      FileUtils.mkdir_p(root)
      Dir.mktmpdir("reproduction-", root)
    end

    def replay(context, workspace)
      @progress.event("bundle.replay.started", "Executing archived launcher")
      run_script(context, workspace)
      compare(context, workspace)
    end

    def run_script(context, workspace)
      raise Error, "reproduction script failed" unless
        system(replay_environment(workspace), *script_command(context.script))
    end

    def replay_environment(workspace)
      env = {
        "ACCEPTANCE_REPRODUCE_DIR" => workspace,
        ProgressReporter::ENVIRONMENT_KEY => progress_path(workspace)
      }
      env["ACCEPTANCE_REPRODUCE_PROOF"] = @proof_id if @proof_id
      env
    end

    def script_command(script)
      return [RbConfig.ruby, script] if File.extname(script) == ".rb"

      ["bash", script]
    end

    def compare(context, workspace)
      replayed = Evidence.load(evidence_path(workspace))
      ReproductionComparison.new(context).call(replayed)
      report_comparison(context)
    end

    def evidence_path(workspace)
      File.join(workspace, "acceptance-suite", "build",
                "acceptance.red-evidence.json")
    end

    def report_comparison(context)
      ids = context.proofs.map { |proof| proof.fetch("id") }
      @progress.event(
        "bundle.comparison.verified",
        "Archived evidence matches replayed proof results",
        proof_ids: ids
      )
      puts "REPRODUCED: #{ids.join(", ")}"
    end

    def announce_workspace(workspace)
      puts "Replay workspace: #{workspace}"
      puts "Progress events: #{progress_path(workspace)}"
    end

    def progress_path(workspace)
      File.join(workspace, "progress.jsonl")
    end
  end
end
