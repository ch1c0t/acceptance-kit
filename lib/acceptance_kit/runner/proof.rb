# frozen_string_literal: true

module AcceptanceKit
  # Executes one proof and classifies mismatches separately from setup failures.
  class ProofRun
    def initialize(root, work, runner, fixtures, progress: nil)
      @root = root
      @work = work
      @runner = runner
      @fixtures = fixtures
      @progress = progress
    end

    def call(proof)
      observed = nil
      @progress&.event(
        "proof.started", "Starting proof #{proof.fetch("id")}",
        proof_id: proof.fetch("id"), tests: proof.fetch("tests")
      )
      observed = execute(proof)
      ProofVerifier.call(observed, proof.fetch("expected"))
      verified(proof, observed)
      result(proof, "verified", observed, nil)
    rescue StandardError => e
      report_failure(proof, observed, e)
      result(proof, "failed", observed, e.message)
    end

    def execute(proof)
      artifact = @fixtures.build(proof)
      report = report_path(proof)
      request = TestCommand::Request.new(
        root: @root, config: @runner, tests: proof.fetch("tests"),
        artifact: artifact, report: report, log_path: test_log_path(proof)
      )
      command = TestCommand.call(request, progress: @progress)
      RSpecReport.call(report, command)
    end

    def verified(proof, observed)
      @progress&.event(
        "proof.verified", "RED behavior verified for #{proof.fetch("id")}",
        proof_id: proof.fetch("id"), observed: observed
      )
    end

    def report_failure(proof, observed, error)
      if observed
        @progress&.event(
          "proof.not_reproduced", "RED expectation did not match " \
          "#{proof.fetch("id")}", proof_id: proof.fetch("id"),
          error_class: error.class.name
        )
      else
        @progress&.event(
          "proof.infrastructure_error", "Proof could not reach verification",
          proof_id: proof.fetch("id"), error_class: error.class.name
        )
      end
    end

    def report_path(proof)
      File.join(@work, "reports", "#{slug(proof)}.rspec.json")
    end

    def test_log_path(proof)
      File.join(@work, "logs", "#{slug(proof)}.test.log")
    end

    def slug(proof)
      proof.fetch("id").gsub(/[^a-z0-9._-]/i, "-")
    end

    def result(proof, status, observed, error)
      target = proof.fetch("known_bad")
      known_bad = target.slice("repository", "revision")
      data = { "id" => proof.fetch("id"), "tests" => proof.fetch("tests"),
               "status" => status, "known_bad" => known_bad,
               "expected" => proof.fetch("expected") }
      data["observed"] = observed if observed
      data["error"] = error if error
      data
    end
  end
end
