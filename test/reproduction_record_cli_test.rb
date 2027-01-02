# frozen_string_literal: true

require_relative "test_helper"

class ReproductionRecordCLITest < Minitest::Test
  def test_parses_a_record_and_explicit_execution_flag
    options = AcceptanceKit::CLI.reproduction_options(
      ["--record", "https://github.com/o/r/pull/2#issuecomment-3",
       "--proof", "proof.one", "--yes"]
    )
    assert_equal "https://github.com/o/r/pull/2#issuecomment-3",
                 options[:record]
    assert_equal "proof.one", options[:proof]
    assert options[:execute]
  end

  def test_parses_pr_head_record_selection
    head = "a" * 40
    options = AcceptanceKit::CLI.reproduction_options(
      ["--record", "https://github.com/o/r/pull/2", "--head", head]
    )
    assert_equal head, options[:head]
  end

  def test_rejects_head_without_a_record
    error = assert_raises(AcceptanceKit::Error) do
      AcceptanceKit::CLI.reproduction_options(["--head", "a" * 40])
    end
    assert_includes error.message, "requires --record"
  end

  def test_rejects_execution_consent_for_artifact_bundles
    error = assert_raises(AcceptanceKit::Error) do
      AcceptanceKit::CLI.reproduction_options(
        ["--artifact-dir", "proof", "--yes"]
      )
    end
    assert_includes error.message, "only valid with --record"
  end

  def test_requires_exactly_one_input
    error = assert_raises(AcceptanceKit::Error) do
      AcceptanceKit::CLI.reproduction_options([])
    end
    assert_includes error.message, "exactly one reproduction input"
  end
end
