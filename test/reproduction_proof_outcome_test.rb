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
    Dir.mktmpdir { |dir| assert_mixed_outcome(dir) }
  end

  private

  def assert_mixed_outcome(dir)
    proofs = [
      { "id" => "proof.mismatch", "status" => "failed",
        "observed" => { "tests_failed" => 0 } },
      { "id" => "proof.build", "status" => "failed", "error" => "build failed" }
    ]
    write_evidence(dir, proofs)
    result, events = classify(dir, success: false)
    assert_equal 1, result
    assert_includes events, "result.incomplete"
    refute_includes events, "result.red_not_reproduced"
  end

  def classify(dir, success:)
    reporter = AcceptanceKit::ProgressReporter.new(
      log_path: File.join(dir, "progress.jsonl")
    )
    result = execute_outcome(dir, reporter, success)
    [result, read_events(dir)]
  end

  def execute_outcome(dir, reporter, success)
    status = process_status(success)
    result = nil
    _output, = capture_io do
      result = AcceptanceKit::ReproductionProofOutcome.new(
        workspace(dir), reporter
      ).call(status)
    end
    result
  end

  def process_status(success)
    Struct.new(:success?, :exitstatus, :termsig).new(
      success, success ? 0 : 1, nil
    )
  end

  def read_events(dir)
    path = File.join(dir, "progress.jsonl")
    File.readlines(path).map { |line| JSON.parse(line).fetch("event") }
  end

  def workspace(dir)
    Struct.new(:path).new(dir)
  end

  def write_evidence(dir, proofs)
    folder = File.join(dir, "acceptance-suite", "build")
    FileUtils.mkdir_p(folder)
    File.write(
      File.join(folder, "acceptance.red-evidence.json"),
      JSON.generate("proofs" => proofs)
    )
  end
end
