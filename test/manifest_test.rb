# frozen_string_literal: true

require_relative "test_helper"

# Tests acceptance manifest validation and error handling.
class ManifestTest < Minitest::Test
  def setup
    path = File.join(ROOT, "examples/proof-manifest.yml")
    @data = YAML.safe_load_file(path)
  end

  def test_accepts_example
    assert_equal 1, AcceptanceKit::Manifest.validate(@data)["version"]
  end

  def test_rejects_movable_known_bad_ref
    @data["proofs"][0]["known_bad"]["revision"] = "main"
    assert_raises(AcceptanceKit::Error) do
      AcceptanceKit::Manifest.validate(@data)
    end
  end

  def test_rejects_movable_kit_ref
    @data["acceptance_kit"]["revision"] = "main"
    assert_raises(AcceptanceKit::Error) do
      AcceptanceKit::Manifest.validate(@data)
    end
  end

  def test_rejects_unknown_top_level_fields
    @data["kit_ref"] = "a" * 64
    assert_raises(AcceptanceKit::Error) do
      AcceptanceKit::Manifest.validate(@data)
    end
  end

  def test_rejects_duplicate_proof_ids
    @data["proofs"] << @data["proofs"][0].dup
    assert_raises(AcceptanceKit::Error) do
      AcceptanceKit::Manifest.validate(@data)
    end
  end
end
