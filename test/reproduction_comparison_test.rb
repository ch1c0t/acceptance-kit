# frozen_string_literal: true

require_relative "test_helper"

# Tests stable RED outcome comparison across replay-specific diagnostics.
class ReproductionComparisonTest < Minitest::Test
  def test_ignores_volatile_fields_inside_failure_messages
    original = evidence("pid=10 finished_at=100")
    replay = evidence("pid=20 finished_at=200")
    context = comparison_context(original)

    assert_nil AcceptanceKit::ReproductionComparison.new(context).call(replay)
  end

  def test_rejects_a_changed_failure_count
    original = evidence("pid=10")
    replay = evidence("pid=20")
    replay.dig("proofs", 0, "observed")["tests_failed"] = 0
    error = assert_raises(AcceptanceKit::Error) do
      AcceptanceKit::ReproductionComparison.new(
        comparison_context(original)
      ).call(replay)
    end
    assert_equal(
      "replayed proof execution.default-sigpipe-disposition " \
      "observed.tests_failed differs",
      error.message
    )
  end

  private

  def comparison_context(evidence)
    AcceptanceKit::ReproductionBundle::Context.new(
      evidence: evidence, proofs: evidence.fetch("proofs")
    )
  end

  def evidence(details)
    {
      "project" => { "repository" => "owner/project" },
      "suite" => {
        "repository" => "owner/suite", "revision" => "b" * 40,
        "base_revision" => "c" * 40
      },
      "change" => {
        "repository" => "owner/suite", "revision" => "b" * 40
      },
      "run" => { "kit_revision" => "d" * 40, "ruby_version" => RUBY_VERSION },
      "status" => "verified", "proofs" => [proof(details)]
    }
  end

  def proof(details)
    {
      "id" => "execution.default-sigpipe-disposition",
      "tests" => ["spec/acceptance/execution/signal_semantics_spec.rb"],
      "status" => "verified",
      "known_bad" => {
        "repository" => "owner/project", "revision" => "a" * 40
      },
      "expected" => {
        "process_exit_code" => 1, "tests_total" => 1, "tests_failed" => 1,
        "failure_contains" => [
          "expected one completion exit=141", '"exit_code" => 0'
        ]
      },
      "observed" => {
        "process_exit_code" => 1, "tests_total" => 1, "tests_failed" => 1,
        "failure_messages" => [
          "expected one completion exit=141; #{details}; \"exit_code\" => 0"
        ]
      }
    }
  end
end
