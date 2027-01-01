# frozen_string_literal: true

require_relative "test_helper"

# Tests mapping changed paths to registered acceptance proofs.
class RunnerSelectionTest < Minitest::Test
  def setup
    @manifest = AcceptanceKit::Manifest.load(
      File.join(ROOT, "examples/proof-manifest.yml")
    )
  end

  def test_selects_proof_for_changed_test
    result = AcceptanceKit::Selection.call(
      ["spec/acceptance/signals_spec.rb"], @manifest
    )
    assert_equal 1, result.proofs.size
    assert_empty result.missing
  end

  def test_selects_one_registered_proof
    proof_id = @manifest.fetch("proofs").first.fetch("id")
    result = AcceptanceKit::Selection.call(
      ["spec/acceptance/signals_spec.rb"], @manifest, proof_id
    )
    ids = result.proofs.map { |proof| proof.fetch("id") }
    assert_equal [proof_id], ids
  end

  def test_rejects_unknown_proof
    assert_raises(AcceptanceKit::Error) do
      AcceptanceKit::Selection.call(
        ["spec/acceptance/signals_spec.rb"], @manifest, "unknown.proof"
      )
    end
  end

  def test_rejects_proof_outside_changed_tests
    proof_id = @manifest.fetch("proofs").first.fetch("id")
    assert_raises(AcceptanceKit::Error) do
      AcceptanceKit::Selection.call(["README.md"], @manifest, proof_id)
    end
  end

  def test_selects_all_for_shared_support
    result = AcceptanceKit::Selection.call(
      ["spec/support/process.rb"], @manifest
    )
    assert_equal @manifest["proofs"], result.proofs
  end

  def test_rejects_unregistered_test
    result = AcceptanceKit::Selection.call(
      ["spec/acceptance/new_spec.rb"], @manifest
    )
    assert_equal ["spec/acceptance/new_spec.rb"], result.missing
  end

  def test_ignores_unrelated_files
    result = AcceptanceKit::Selection.call(["README.md"], @manifest)
    assert_empty result.proofs
    assert_empty result.missing
  end
end
