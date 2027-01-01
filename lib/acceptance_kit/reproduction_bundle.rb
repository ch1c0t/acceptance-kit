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
      env = { "ACCEPTANCE_REPRODUCE_DIR" => workspace }
      env["ACCEPTANCE_REPRODUCE_PROOF"] = @proof_id if @proof_id
      puts "Validated RED evidence and reproduction script."
      raise Error, "reproduction script failed" unless
        system(env, *script_command(context.script))

      compare(context, workspace)
      puts "Replay workspace: #{workspace}"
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
      puts "REPRODUCED: #{ids.join(", ")}"
    end
  end
end
