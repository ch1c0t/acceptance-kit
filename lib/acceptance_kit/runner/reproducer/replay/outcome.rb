# frozen_string_literal: true

require "json"

module AcceptanceKit
  # Classifies replay evidence independently of the child process exit code.
  class ReproductionProofOutcome
    def initialize(workspace, progress)
      @workspace = workspace
      @progress = progress
    end

    def call(status)
      proofs = read_proofs
      failures = proofs.reject { |proof| proof["status"] == "verified" }
      return verified(proofs) if proofs.any? && failures.empty? &&
                                 status.success?
      return runner_failed(status, proofs) if proofs.any? && failures.empty?
      return failed(status, failures) unless failures.empty?

      no_proof(status)
    end

    private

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
      if mismatches.any? && infrastructure.any?
        incomplete(status, mismatches, infrastructure)
      elsif mismatches.any?
        not_reproduced(status, mismatches)
      else
        infrastructure_error(status, infrastructure)
      end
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
      name = code.zero? ? "result.no_proof" : "result.infrastructure_error"
      message = code.zero? ?
        "NO RED PROOF EXECUTED: no evidence was produced" :
        "INFRASTRUCTURE ERROR: pinned runner exited without proof evidence"
      @progress&.event(name, message, exit_code: code)
      code.zero? ? 1 : code
    end

    def read_proofs
      path = File.join(
        @workspace.path, "acceptance-suite", "build",
        "acceptance.red-evidence.json"
      )
      return [] unless File.file?(path)

      document = JSON.parse(File.read(path))
      valid = document.is_a?(Hash) && document["proofs"].is_a?(Array)
      raise Error, "proof evidence has an invalid structure" unless valid

      document.fetch("proofs")
    rescue JSON::ParserError => e
      raise Error, "proof evidence is invalid JSON: #{e.message}"
    end

    def ids(proofs)
      proofs.map { |proof| proof.fetch("id") }
    end

    def exit_code(status)
      Command.exit_code(status)
    end
  end
end
