# frozen_string_literal: true

require "digest"
require "fileutils"
require "json"
require "minitest/autorun"
require "open3"
require "rbconfig"
require "tmpdir"

# Runs the SIGPIPE test from acceptance-suite PR #29 through RED and replay.
class SigpipeTddCycleTest < Minitest::Test
  KIT_ROOT = File.expand_path("..", __dir__)
  SUITE_URL = "https://github.com/ch1c0t/alpine-agent-executor.acceptance.git"
  CHANGE_URL = "https://github.com/ch1c0t/alpine-agent-executor.acceptance/pull/29"
  BASE_SHA = "7b563300403ccbeba3dbd8d00fb500fc572b4848914684e3fee581b6ef372341"
  SUITE_SHA = "3d8a35944129f9a99a4d99aa1b649ffe0fc2367d6cc1a79fa9c2957882c0ddcc"
  FIXTURE_SHA = "e69a913fefcb4597fc8edcdf213c149d40ea74321770435c28848acf4a8a0423"
  PROOF_ID = "execution.default-sigpipe-disposition"
  TEST_PATH = "spec/acceptance/execution/signal_semantics_spec.rb"

  def test_real_sigpipe_red_proof_and_reproduction
    Dir.mktmpdir("acceptance-kit-sigpipe-") do |root|
      suite = checkout_suite(root)
      begin
        prove(suite, root)
        validate_evidence(suite, root)
        reproduce(suite, root)
      ensure
        preserve_artifact(suite)
      end
    end
  end

  private

  def checkout_suite(root)
    suite = File.join(root, "suite")
    git("clone", "--no-checkout", SUITE_URL, suite)
    ref = "+refs/pull/29/head:refs/acceptance-kit/pr-29"
    git("-C", suite, "fetch", "origin", ref)
    git("-C", suite, "checkout", "--detach", SUITE_SHA)
    assert_equal SUITE_SHA, git("-C", suite, "rev-parse", "HEAD")
    assert_equal BASE_SHA, git("-C", suite, "rev-parse", "HEAD^")
    suite
  end

  def prove(suite, root)
    run_kit(root, "prove", *proof_arguments(suite))
    assert File.file?(evidence_path(suite))
  end

  def proof_arguments(suite)
    [
      "--root", suite, "--manifest", ".acceptance-kit.yml",
      "--base", BASE_SHA, "--head", SUITE_SHA
    ]
  end

  def validate_evidence(suite, root)
    data = JSON.parse(File.read(evidence_path(suite)))
    assert_red_result(data)
    run_kit(root, "validate-evidence", evidence_path(suite))
    assert_script_digest(suite)
  end

  def assert_red_result(data)
    assert_equal "verified", data.fetch("status")
    assert_equal SUITE_SHA, data.dig("suite", "revision")
    assert_equal kit_revision, data.dig("run", "kit_revision")
    assert_equal PROOF_ID, data.dig("proofs", 0, "id")
    assert_equal [TEST_PATH], data.dig("proofs", 0, "tests")
    assert_equal FIXTURE_SHA, data.dig("proofs", 0, "known_bad", "revision")
    assert_expected_failure(data.dig("proofs", 0))
  end

  def assert_expected_failure(proof)
    expected = proof.fetch("expected")
    observed = proof.fetch("observed")
    fields = %w[process_exit_code tests_total tests_failed]
    assert_equal [1, 1, 1], fields.map { |key| expected.fetch(key) }
    assert_equal [1, 1, 1], fields.map { |key| observed.fetch(key) }
    messages = observed.fetch("failure_messages").join("\n")
    assert_includes messages, "expected one completion exit=141"
    assert_includes messages, '"exit_code" => 0'
  end

  def assert_script_digest(suite)
    build = File.join(suite, "build")
    script = File.join(build, "acceptance.red-reproduce.rb")
    metadata = JSON.parse(
      File.read(File.join(build, "acceptance.red-reproduction.json"))
    )
    assert File.executable?(script)
    assert_equal Digest::SHA256.file(script).hexdigest,
                 metadata.fetch("script_sha256")
  end

  def reproduce(suite, root)
    output = run_kit(
      root, "reproduce", "--artifact-dir", File.join(suite, "build")
    )
    assert_includes output, "REPRODUCED: #{PROOF_ID}"
  end

  def run_kit(root, *arguments)
    output, error, status = Open3.capture3(
      environment(root), RbConfig.ruby,
      File.join(KIT_ROOT, "bin/acceptance-kit"), *arguments
    )
    assert status.success?, "#{output}\n#{error}"
    output
  end

  def environment(root)
    {
      "ACCEPTANCE_KIT_REVISION" => kit_revision,
      "ACCEPTANCE_CHANGE_ID" => "PR-29",
      "ACCEPTANCE_CHANGE_URL" => CHANGE_URL,
      "ACCEPTANCE_KIT_CACHE_HOME" => File.join(root, "cache"),
      "ACCEPTANCE_KIT_STATE_HOME" => File.join(root, "state")
    }
  end

  def kit_revision
    @kit_revision ||= git("-C", KIT_ROOT, "rev-parse", "HEAD")
  end

  def evidence_path(suite)
    File.join(suite, "build", "acceptance.red-evidence.json")
  end

  def preserve_artifact(suite)
    target = ENV["TDD_CYCLE_ARTIFACT_DIR"]
    return unless target && !target.empty?
    return unless File.directory?(File.join(suite, "build"))

    FileUtils.rm_rf(target)
    FileUtils.mkdir_p(target)
    FileUtils.cp_r(File.join(suite, "build"), target)
  end

  def git(*arguments)
    output, error, status = Open3.capture3("git", *arguments)
    assert status.success?, error
    output.strip
  end
end
