# frozen_string_literal: true

require_relative "test_helper"

# Tests validation of GREEN and RED evidence documents.
class EvidenceTest < Minitest::Test
  def test_accepts_red_example
    path = File.join(ROOT, "examples/red-evidence.json")
    assert_equal "verified", AcceptanceKit::Evidence.load(path)["status"]
  end

  def test_accepts_pinned_kit_revision
    path = File.join(ROOT, "examples/red-evidence.json")
    data = JSON.parse(File.read(path))
    data["run"]["kit_revision"] = "a" * 40
    assert_equal "verified", AcceptanceKit::Evidence.validate(data)["status"]
  end

  def test_rejects_invalid_kit_revision
    path = File.join(ROOT, "examples/red-evidence.json")
    data = JSON.parse(File.read(path))
    data["run"]["kit_revision"] = "main"
    assert_raises(AcceptanceKit::Error) do
      AcceptanceKit::Evidence.validate(data)
    end
  end

  def test_rejects_red_without_expected_failure
    path = File.join(ROOT, "examples/red-evidence.json")
    data = JSON.parse(File.read(path))
    data["proofs"][0]["observed"]["tests_failed"] = 0
    assert_raises(AcceptanceKit::Error) do
      AcceptanceKit::RedEvidence.validate(data)
    end
  end

  def test_rejects_relative_change_url
    path = File.join(ROOT, "examples/red-evidence.json")
    data = JSON.parse(File.read(path))
    data["change"]["url"] = "/pull/1"
    assert_raises(AcceptanceKit::Error) do
      AcceptanceKit::RedEvidence.validate(data)
    end
  end

  def test_accepts_green_example
    path = File.join(ROOT, "examples/green-evidence.json")
    assert_equal "passed", AcceptanceKit::Evidence.load(path)["status"]
  end

  def test_rejects_green_with_failed_tests
    path = File.join(ROOT, "examples/green-evidence.json")
    data = JSON.parse(File.read(path))
    data["result"]["tests_failed"] = 1
    assert_raises(AcceptanceKit::Error) do
      AcceptanceKit::GreenEvidence.validate(data)
    end
  end
  def test_rejects_invalid_run_id
    path = File.join(ROOT, "examples/red-evidence.json")
    data = JSON.parse(File.read(path))
    data["run"]["id"] = true
    error = assert_raises(AcceptanceKit::Error) do
      AcceptanceKit::RedEvidence.validate(data)
    end
    assert_equal "invalid run ID", error.message
  end

  def test_rejects_invalid_run_timestamp
    path = File.join(ROOT, "examples/red-evidence.json")
    data = JSON.parse(File.read(path))
    data["run"]["started_at"] = "tomorrow"
    error = assert_raises(AcceptanceKit::Error) do
      AcceptanceKit::RedEvidence.validate(data)
    end
    assert_equal "started_at must be an ISO 8601 timestamp", error.message
  end

end
