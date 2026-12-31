# frozen_string_literal: true

module AcceptanceKit
  # Executes one proof against its pinned fixture and verifies the observed result.
  class ProofRun
    def initialize(root, work, runner, fixtures)
      @root = root
      @work = work
      @runner = runner
      @fixtures = fixtures
    end

    def call(proof)
      observed = execute(proof)
      result(proof, "verified", observed, nil)
    rescue StandardError => e
      result(proof, "failed", observed, e.message)
    end

    def execute(proof)
      artifact = @fixtures.build(proof)
      report = report_path(proof)
      request = TestCommand::Request.new(
        root: @root, config: @runner, tests: proof.fetch("tests"),
        artifact: artifact, report: report, log_path: test_log_path(proof)
      )
      command = TestCommand.call(request)
      observed = RSpecReport.call(report, command)
      ProofVerifier.call(observed, proof.fetch("expected"))
      observed
    end

    def report_path(proof)
      name = slug(proof)
      File.join(@work, "reports", "#{name}.rspec.json")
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
