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
      @progress = ProgressReporter.new(
        log_path: File.join(workspace, "progress.jsonl")
      )
      @progress.event(
        "bundle.validated", "Validated archived RED evidence and launcher",
        proof_ids: context.proofs.map { |proof| proof.fetch("id") }
      )
      replay(context, workspace)
      0
    end

    private

    def create_workspace
      root = File.join(@repository_cache.state_root, "reproductions")
      FileUtils.mkdir_p(root)
      Dir.mktmpdir("reproduction-", root)
    end

    def replay(context, workspace)
      env = {
        "ACCEPTANCE_REPRODUCE_DIR" => workspace,
        ProgressReporter::ENVIRONMENT_KEY => progress_path(workspace)
      }
      env["ACCEPTANCE_REPRODUCE_PROOF"] = @proof_id if @proof_id
      @progress.event("bundle.replay.started", "Executing archived launcher")
      raise Error, "reproduction script failed" unless
        system(env, *script_command(context.script))

      compare(context, workspace)
      puts "Replay workspace: #{workspace}"
      puts "Progress events: #{progress_path(workspace)}"
    end

    def script_command(script)
      return [RbConfig.ruby, script] if File.extname(script) == ".rb"

      ["bash", script]
    end

    def compare(context, workspace)
      path = File.join(workspace, "acceptance-suite", "build",
                       "acceptance.red-evidence.json")
      replayed = Evidence.load(path)
      ReproductionComparison.new(context).call(replayed)
      ids = context.proofs.map { |proof| proof.fetch("id") }
      @progress.event(
        "bundle.comparison.verified",
        "Archived evidence matches replayed proof results",
        proof_ids: ids
      )
      puts "REPRODUCED: #{ids.join(", ")}"
    end

    def progress_path(workspace)
      File.join(workspace, "progress.jsonl")
    end
  end
end
