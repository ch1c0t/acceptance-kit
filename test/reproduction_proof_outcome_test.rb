# frozen_string_literal: true

require_relative "test_helper"
require "json"
require "tmpdir"

# Tests classification of replay evidence and the child process result.
class ReproductionProofOutcomeTest < Minitest::Test
  def test_requires_proof_evidence_after_a_successful_exit
    Dir.mktmpdir do |dir|
      result, events = classify(dir, success: true)
      assert_equal 1, result
      assert_includes events, "result.no_proof"
    end
  end

  def test_reports_verified_when_all_proofs_match
    Dir.mktmpdir do |dir|
      write_evidence(dir, [{ "id" => "proof.one", "status" => "verified" }])
      result, events = classify(dir, success: true)
      assert_equal 0, result
      assert_includes events, "result.red_verified"
    end
  end

  def test_distinguishes_behavior_mismatch_from_infrastructure_failure
    Dir.mktmpdir do |dir|
      proofs = [
        { "id" => "proof.mismatch", "status" => "failed",
          "observed" => { "tests_failed" => 0 } },
        { "id" => "proof.build", "status" => "failed",
          "error" => "build failed" }
      ]
      write_evidence(dir, proofs)
      result, events = classify(dir, success: false)
      assert_equal 1, result
      assert_includes events, "result.incomplete"
      refute_includes events, "result.red_not_reproduced"
    end
  end

  private

  def classify(dir, success:)
    reporter = AcceptanceKit::ProgressReporter.new(
      log_path: File.join(dir, "progress.jsonl")
    )
    status = Struct.new(:success?, :exitstatus, :termsig).new(
      success, success ? 0 : 1, nil
    )
    result = nil
    _output, = capture_io do
      result = AcceptanceKit::ReproductionProofOutcome.new(
        workspace(dir), reporter
      ).call(status)
    end
    events = File.readlines(File.join(dir, "progress.jsonl")).map do |line|
      JSON.parse(line).fetch("event")
    end
    [result, events]
  end

  def workspace(dir)
    FileUtils.mkdir_p(File.join(dir, "acceptance-suite", "build"))
    Struct.new(:path).new(dir)
  end

  def write_evidence(dir, proofs)
    path = File.join(
      dir, "acceptance-suite", "build", "acceptance.red-evidence.json"
    )
    File.write(path, JSON.generate("proofs" => proofs))
  end
end
