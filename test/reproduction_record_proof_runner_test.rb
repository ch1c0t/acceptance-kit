# frozen_string_literal: true

require_relative "test_helper"
require "tmpdir"

class ReproductionRecordProofRunnerTest < Minitest::Test
  def test_passes_explicit_proof_selection_to_the_pinned_runner
    runner = build_runner("proof.one")
    assert_equal ["--proof", "proof.one"], runner.send(:proof_arguments)
  end

  def test_preserves_environment_proof_selection_for_archived_launchers
    runner = build_runner
    previous = ENV["ACCEPTANCE_REPRODUCE_PROOF"]
    ENV["ACCEPTANCE_REPRODUCE_PROOF"] = "legacy.proof"
    assert_equal ["--proof", "legacy.proof"], runner.send(:proof_arguments)
  ensure
    ENV["ACCEPTANCE_REPRODUCE_PROOF"] = previous
  end

  def test_passes_a_shared_progress_log_to_the_pinned_runner
    runner = build_runner
    environment = runner.send(:environment)
    assert_equal "/tmp/reproduction/progress.jsonl",
                 environment.fetch("ACCEPTANCE_KIT_PROGRESS_LOG")
  end

  private

  def build_runner(proof_id = nil)
    workspace = Struct.new(:path, :cache_home, :state_home).new(
      "/tmp/reproduction", "/tmp/cache", "/tmp/state"
    )
    AcceptanceKit::ReproductionProofRunner.new(
      { "manifest_path" => ".acceptance-kit.yml",
        "change_url" => "https://github.com/o/r/pull/1",
        "kit_sha" => "a" * 40 },
      workspace, proof_id
    )
  end
end
