# frozen_string_literal: true

require_relative "test_helper"
require "json"
require "rbconfig"
require "tmpdir"

# Tests execution and verification of individual proof cases.
class RunnerProofTest < Minitest::Test
  def test_evidence_keeps_only_the_pinned_fixture_identity
    target = { "repository" => "ch1c0t/project",
               "revision" => "a" * 40, "build" => [["make"]],
               "artifact" => "build/app" }
    proof = { "id" => "proof.one", "tests" => ["spec/one_spec.rb"],
              "known_bad" => target, "expected" => {} }
    result = AcceptanceKit::ProofRun.new(nil, nil, nil, nil).result(
      proof, "verified", { "tests_total" => 1 }, nil
    )
    assert_equal({ "repository" => "ch1c0t/project",
                   "revision" => "a" * 40 }, result.fetch("known_bad"))
  end

  def test_reports_expectation_mismatch_as_not_reproduced
    Dir.mktmpdir do |dir|
      result, events = run_mismatched_proof(dir)
      assert_equal "failed", result.fetch("status")
      assert result.fetch("observed")
      assert_includes events, "proof.not_reproduced"
      refute_includes events, "proof.infrastructure_error"
    end
  end

  private

  def run_mismatched_proof(dir)
    root = File.join(dir, "suite")
    work = File.join(root, "work")
    FileUtils.mkdir_p(root)
    artifact = File.join(dir, "known-bad")
    File.write(artifact, "fixture")
    fixtures = Object.new
    fixtures.define_singleton_method(:build) { |_proof| artifact }
    progress = AcceptanceKit::ProgressReporter.new(
      log_path: File.join(dir, "progress.jsonl")
    )
    proof = proof_case
    result = nil
    _output, = capture_io do
      result = AcceptanceKit::ProofRun.new(
        root, work, runner_config, fixtures, progress: progress
      ).call(proof)
    end
    events = File.readlines(File.join(dir, "progress.jsonl")).map do |line|
      JSON.parse(line).fetch("event")
    end
    [result, events]
  end

  def runner_config
    script = <<~RUBY
      report = {
        "summary" => { "example_count" => 1, "failure_count" => 1 },
        "examples" => [
          { "exception" => { "message" => "wrong diagnostic" } }
        ]
      }
      File.write(ARGV.fetch(0), JSON.generate(report))
      exit 1
    RUBY
    { "command" => [RbConfig.ruby, "-e", script, "{report}"],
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
