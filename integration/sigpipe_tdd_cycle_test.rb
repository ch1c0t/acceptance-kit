# frozen_string_literal: true

require "digest"
require "json"
require "minitest/autorun"
require "tmpdir"
require_relative "support/sigpipe_tdd_cycle"

# Tests the real SIGPIPE acceptance test through RED and replay.
class SigpipeTddCycleTest < Minitest::Test
  def test_real_sigpipe_red_proof_and_reproduction
    Dir.mktmpdir("acceptance-kit-sigpipe-") do |root|
      suite = SigpipeTddCycle::Suite.new(root)
      cycle = SigpipeTddCycle::Cycle.new(root, suite.path)
      assert_cycle(cycle, suite.path)
    end
  end

  private

  def assert_cycle(cycle, suite)
    begin
      data = cycle.prove
      assert_red_result(data, suite, cycle.kit_revision)
      cycle.validate
      assert_includes cycle.reproduce, "REPRODUCED: #{SigpipeTddCycle::PROOF_ID}"
    ensure
      cycle.preserve_artifact
    end
  end

  def assert_red_result(data, suite, kit)
    assert_equal "verified", data.fetch("status")
    assert_equal SigpipeTddCycle::SUITE_SHA, data.dig("suite", "revision")
    assert_equal kit, data.dig("run", "kit_revision")
    proof = data.fetch("proofs").fetch(0)
    assert_equal SigpipeTddCycle::PROOF_ID, proof.fetch("id")
    assert_expected_failure(proof)
    assert_script_digest(suite)
  end

  def assert_expected_failure(proof)
    assert_equal SigpipeTddCycle::FIXTURE_SHA,
                 proof.dig("known_bad", "revision")
    assert_equal [SigpipeTddCycle::TEST_PATH], proof.fetch("tests")
    assert_expected_counts(proof)
    assert_failure_fragments(proof)
  end

  def assert_expected_counts(proof)
    fields = %w[process_exit_code tests_total tests_failed]
    expected = fields.map { |key| proof.dig("expected", key) }
    observed = fields.map { |key| proof.dig("observed", key) }
    assert_equal [1, 1, 1], expected
    assert_equal [1, 1, 1], observed
  end

  def assert_failure_fragments(proof)
    messages = proof.dig("observed", "failure_messages").join("\n")
    assert_includes messages, "expected one completion exit=141"
    assert_includes messages, '"exit_code" => 0'
  end

  def assert_script_digest(suite)
    build = File.join(suite, "build")
    script = File.join(build, "acceptance.red-reproduce.rb")
    metadata_path = File.join(build, "acceptance.red-reproduction.json")
    metadata = JSON.parse(File.read(metadata_path))
    assert File.executable?(script)
    assert_equal Digest::SHA256.file(script).hexdigest,
                 metadata.fetch("script_sha256")
  end
end
