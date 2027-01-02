# frozen_string_literal: true

require_relative "test_helper"

class ReproductionRecordProofRunnerTest < Minitest::Test
  def test_passes_explicit_proof_selection_to_the_pinned_runner
    workspace = Struct.new(:path).new("/tmp/reproduction")
    runner = AcceptanceKit::ReproductionProofRunner.new(
      { "manifest_path" => ".acceptance-kit.yml" }, workspace, "proof.one"
    )
    assert_equal ["--proof", "proof.one"], runner.send(:proof_arguments)
  end

  def test_preserves_environment_proof_selection_for_archived_launchers
    workspace = Struct.new(:path).new("/tmp/reproduction")
    runner = AcceptanceKit::ReproductionProofRunner.new(
      { "manifest_path" => ".acceptance-kit.yml" }, workspace
    )
    previous = ENV["ACCEPTANCE_REPRODUCE_PROOF"]
    ENV["ACCEPTANCE_REPRODUCE_PROOF"] = "legacy.proof"
    assert_equal ["--proof", "legacy.proof"], runner.send(:proof_arguments)
  ensure
    ENV["ACCEPTANCE_REPRODUCE_PROOF"] = previous
  end
end
