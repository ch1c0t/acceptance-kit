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
    error = comparison_error(original, replay)
    assert_equal "replayed proof execution.default-sigpipe-disposition " \
                 "observed.tests_failed differs", error.message
  end

  private

  def comparison_error(original, replay)
    context = comparison_context(original)
    assert_raises(AcceptanceKit::Error) do
      AcceptanceKit::ReproductionComparison.new(context).call(replay)
    end
  end

  def comparison_context(data)
    AcceptanceKit::ReproductionBundle::Context.new(
      evidence: data, proofs: data.fetch("proofs")
    )
  end

  def evidence(details)
    pins.merge("status" => "verified", "proofs" => [proof(details)])
  end

  def pins
    {
      "project" => project_pin, "suite" => suite_pin,
      "change" => change_pin, "run" => run_pin
    }
  end

  def project_pin
    { "repository" => "owner/project" }
  end

  def suite_pin
    {
      "repository" => "owner/suite", "revision" => "b" * 40,
      "base_revision" => "c" * 40
    }
  end

  def change_pin
    { "repository" => "owner/suite", "revision" => "b" * 40 }
  end

  def run_pin
    { "kit_revision" => "d" * 40, "ruby_version" => RUBY_VERSION }
  end

  def proof(details)
    identity.merge(
      "expected" => expected_outcome, "observed" => observed_outcome(details)
    )
  end

  def identity
    {
      "id" => "execution.default-sigpipe-disposition",
      "tests" => ["spec/acceptance/execution/signal_semantics_spec.rb"],
      "status" => "verified", "known_bad" => known_bad_pin
    }
  end

  def known_bad_pin
    { "repository" => "owner/project", "revision" => "a" * 40 }
  end

  def expected_outcome
    {
      "process_exit_code" => 1, "tests_total" => 1, "tests_failed" => 1,
      "failure_contains" => [
        "expected one completion exit=141", '"exit_code" => 0'
      ]
    }
  end

  def observed_outcome(details)
    {
      "process_exit_code" => 1, "tests_total" => 1, "tests_failed" => 1,
      "failure_messages" => [
        "expected one completion exit=141; #{details}; \"exit_code\" => 0"
      ]
    }
  end
end
