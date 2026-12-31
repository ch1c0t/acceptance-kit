# frozen_string_literal: true

require_relative "test_helper"

# Tests comparison of observed results with expected proof outcomes.
class RunnerVerifierTest < Minitest::Test
  def test_accepts_exact_known_bad_failure
    actual = { "process_exit_code" => 1, "tests_total" => 1,
               "tests_failed" => 1, "failure_messages" => ["broken behavior"] }
    expected = { "process_exit_code" => 1, "tests_total" => 1,
                 "tests_failed" => 1, "failure_contains" => ["broken"] }
    assert_equal ["broken"],
                 AcceptanceKit::ProofVerifier.call(actual, expected)
  end

  def test_rejects_unexpected_pass
    actual = { "process_exit_code" => 0, "tests_total" => 1,
               "tests_failed" => 0, "failure_messages" => [] }
    expected = { "process_exit_code" => 1, "tests_total" => 1,
                 "tests_failed" => 1, "failure_contains" => ["broken"] }
    assert_raises(AcceptanceKit::Error) do
      AcceptanceKit::ProofVerifier.call(actual, expected)
    end
  end
end
