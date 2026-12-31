# frozen_string_literal: true

require_relative "test_helper"

# Tests execution and verification of individual proof cases.
class RunnerProofTest < Minitest::Test
  def test_evidence_keeps_only_the_pinned_fixture_identity
    target = { "repository" => "ch1c0t/project",
               "revision" => "a" * 40, "build" => [["make"]],
               "artifact" => "build/app" }
    proof = { "id" => "proof.one", "tests" => ["spec/one_spec.rb"],
              "known_bad" => target, "expected" => {} }
    result = AcceptanceKit::ProofRun.new(nil, nil, nil, nil).result(
      proof, "verified", { "tests_total" => 1 }, nil
    )
    assert_equal({ "repository" => "ch1c0t/project",
                   "revision" => "a" * 40 }, result.fetch("known_bad"))
  end
end
