# frozen_string_literal: true

require_relative "test_helper"
require "json"
require "rbconfig"
require "tmpdir"

# Tests execution and verification of individual proof cases.
class RunnerProofTest < Minitest::Test
  REPORT_SCRIPT = <<~'RUBY'
    require "json"
    report = {
      "summary" => { "example_count" => 1, "failure_count" => 1 },
      "examples" => [
        { "exception" => { "message" => "wrong diagnostic" } }
      ]
    }
    File.write(ARGV.fetch(0), JSON.generate(report))
    exit 1
  RUBY

  def test_evidence_keeps_only_the_pinned_fixture_identity
    target = { "repository" => "ch1c0t/project", "revision" => "a" * 40,
               "build" => [["make"]], "artifact" => "build/app" }
    proof = { "id" => "proof.one", "tests" => ["spec/one_spec.rb"],
              "known_bad" => target, "expected" => {} }
    result = AcceptanceKit::ProofRun.new(nil, nil, nil, nil).result(
      proof, "verified", { "tests_total" => 1 }, nil
    )
    assert_equal({ "repository" => "ch1c0t/project",
                   "revision" => "a" * 40 }, result.fetch("known_bad"))
  end

  def test_reports_expectation_mismatch_as_not_reproduced
    Dir.mktmpdir { |dir| assert_mismatch_result(dir) }
  end

  private

  def assert_mismatch_result(dir)
    result, events = run_mismatched_proof(dir)
    assert_equal "failed", result.fetch("status")
    assert result.key?("observed"), result.fetch("error")
    assert_includes events, "proof.not_reproduced"
    refute_includes events, "proof.infrastructure_error"
  end

  def run_mismatched_proof(dir)
    root = File.join(dir, "suite")
    FileUtils.mkdir_p(root)
    artifact = File.join(dir, "known-bad")
    File.write(artifact, "fixture")
    fixtures = fixture_builder(artifact)
    progress = AcceptanceKit::ProgressReporter.new(
      log_path: File.join(dir, "progress.jsonl")
    )
    result = call_proof(root, fixtures, progress)
    [result, read_events(dir)]
  end

  def fixture_builder(artifact)
    Object.new.tap do |fixtures|
      fixtures.define_singleton_method(:build) { |_proof| artifact }
    end
  end

  def call_proof(root, fixtures, progress)
    result = nil
    _output, = capture_io do
      result = AcceptanceKit::ProofRun.new(
        root, File.join(root, "work"), runner_config, fixtures,
        progress: progress
      ).call(proof_case)
    end
    result
  end

  def read_events(dir)
    path = File.join(dir, "progress.jsonl")
    File.readlines(path).map { |line| JSON.parse(line).fetch("event") }
  end

  def runner_config
    { "command" => [RbConfig.ruby, "-e", REPORT_SCRIPT, "{report}"],
      "environment" => {} }
  end

  def proof_case
    { "id" => "proof.mismatch", "tests" => ["spec/proof_spec.rb"],
      "known_bad" => { "repository" => "owner/impl", "revision" => "a" * 40 },
      "expected" => {
        "process_exit_code" => 1, "tests_total" => 1, "tests_failed" => 1,
        "failure_contains" => ["expected diagnostic"]
      } }
  end
end
