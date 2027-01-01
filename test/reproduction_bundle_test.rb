# frozen_string_literal: true

require_relative "test_helper"
require_relative "support/reproduction_bundle_fixture"
require "tmpdir"

# Tests validation and evidence comparison for downloaded RED proof bundles.
class ReproductionBundleTest < Minitest::Test
  def setup
    @fixture = ReproductionBundleFixture.new(ROOT)
    @cache = AcceptanceKit::RepositoryCache.new(
      cache_root: File.join(@fixture.directory, "cache"),
      state_root: File.join(@fixture.directory, "state")
    )
  end

  def teardown
    @fixture.remove
  end

  def test_validates_pins_and_selects_one_proof
    context = replay("signals.default-disposition").validate
    assert_equal 12, context.pull_request
    ids = context.proofs.map { |proof| proof.fetch("id") }
    assert_equal ["signals.default-disposition"], ids
  end

  def test_rejects_a_tampered_script
    File.open(@fixture.script_path, "a") { |file| file.puts "echo changed" }
    error = assert_raises(AcceptanceKit::Error) { replay.validate }
    assert_equal "reproduction script digest differs", error.message
  end

  def test_rejects_a_proof_not_in_the_evidence
    error = assert_raises(AcceptanceKit::Error) do
      replay("unknown.proof").validate
    end
    assert_includes error.message, "not present in RED evidence"
  end

  def test_replays_ruby_script_and_retains_workspace
    @fixture.write_copy_script
    assert_successful_replay
    assert_retained_workspace
  end

  def test_replays_legacy_shell_script
    @fixture.write_legacy_shell_script
    assert_successful_replay
  end

  private

  def assert_successful_replay
    output, = capture_io do
      assert_equal 0, replay("signals.default-disposition").call
    end
    assert_includes output, "REPRODUCED: signals.default-disposition"
    assert_includes output, "Replay workspace:"
  end

  def assert_retained_workspace
    paths = Dir.glob(File.join(@fixture.directory, "state",
                               "reproductions", "reproduction-*"))
    assert_equal 1, paths.size
    evidence = File.join(paths.first, "acceptance-suite", "build",
                         "acceptance.red-evidence.json")
    assert File.file?(evidence)
  end

  def replay(proof = nil)
    AcceptanceKit::ReproductionBundle.new(
      @fixture.directory, proof, repository_cache: @cache
    )
  end
end
