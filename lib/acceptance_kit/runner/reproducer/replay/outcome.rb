# frozen_string_literal: true

require_relative "evidence"

module AcceptanceKit
  # Classifies replay evidence independently of the child process exit code.
  class ReproductionProofOutcome
    def initialize(workspace, progress)
      @workspace = workspace
      @progress = progress
      @evidence = ReproductionProofEvidence.new(workspace)
    end

    def call(status)
      proofs = @evidence.read
      return no_proof(status) if proofs.empty?

      failures = proofs.reject { |proof| proof["status"] == "verified" }
      classify(status, proofs, failures)
    end

    private

    def classify(status, proofs, failures)
      return verified(proofs) if failures.empty? && status.success?
      return runner_failed(status, proofs) if failures.empty?

      failed(status, failures)
    end

    def verified(proofs)
      @progress&.event(
        "result.red_verified", "RED VERIFIED: all selected proofs matched",
        proof_ids: ids(proofs), count: proofs.length
      )
      0
    end

    def runner_failed(status, proofs)
      @progress&.event(
        "result.infrastructure_error",
        "INFRASTRUCTURE ERROR: proof evidence was written but the runner " \
        "exited unsuccessfully",
        proof_ids: ids(proofs), exit_code: exit_code(status)
      )
      exit_code(status)
    end

    def failed(status, failures)
      mismatches = failures.select { |proof| proof.key?("observed") }
      infrastructure = failures - mismatches
      report_failures(status, mismatches, infrastructure)
      exit_code(status).zero? ? 1 : exit_code(status)
    end

    def report_failures(status, mismatches, infrastructure)
      return incomplete(status, mismatches, infrastructure) if
        mismatches.any? && infrastructure.any?
      return not_reproduced(status, mismatches) if mismatches.any?

      infrastructure_error(status, infrastructure)
    end

    def incomplete(status, mismatches, infrastructure)
      @progress&.event(
        "result.incomplete", "REPLAY INCOMPLETE: mismatch and " \
        "infrastructure failure",
        not_reproduced: ids(mismatches),
        infrastructure_errors: ids(infrastructure),
        exit_code: exit_code(status)
      )
    end

    def not_reproduced(status, mismatches)
      @progress&.event(
        "result.red_not_reproduced",
        "RED NOT REPRODUCED: observed behavior differed from expectation",
        proof_ids: ids(mismatches), exit_code: exit_code(status)
      )
    end

    def infrastructure_error(status, failures)
      @progress&.event(
        "result.infrastructure_error",
        "INFRASTRUCTURE ERROR: proof could not reach verification",
        proof_ids: ids(failures), exit_code: exit_code(status)
      )
    end

    def no_proof(status)
      code = exit_code(status)
      report_no_proof(code)
      code.zero? ? 1 : code
    end

    def report_no_proof(code)
      name, message = no_proof_message(code)
      @progress&.event(name, message, exit_code: code)
    end

    def no_proof_message(code)
      if code.zero?
        ["result.no_proof", "NO RED PROOF EXECUTED: no evidence was produced"]
      else
        ["result.infrastructure_error",
         "INFRASTRUCTURE ERROR: pinned runner exited without proof evidence"]
      end
    end

    def ids(proofs)
      proofs.map { |proof| proof.fetch("id") }
    end

    def exit_code(status)
      Command.exit_code(status)
    end
  end
end
