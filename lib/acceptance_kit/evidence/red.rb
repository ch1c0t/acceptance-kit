# frozen_string_literal: true

require_relative "../manifest/proof"

module AcceptanceKit
  # Validates evidence documenting known-bad implementation test results.
  module RedEvidence
    module_function

    def validate(data)
      validate_schema(data)
      EvidenceCommon.repository(data, "project")
      suite = EvidenceCommon.pinned(data, "suite")
      validate_change(EvidenceCommon.change(data), suite)
      EvidenceCommon.run(data)
      statuses = validate_proofs(data.fetch("proofs"))
      validate_status(data, statuses)
      data
    end

    def validate_schema(data)
      valid = data["schema"] == "acceptance.red.v1"
      raise Error, "wrong RED evidence schema" unless valid
    end

    def validate_change(change, suite)
      same = change["repository"] == suite["repository"]
      same &&= change["revision"] == suite["revision"]
      raise Error, "RED change must pin the suite revision" unless same
    end

    def validate_proofs(value)
      proofs = Validation.array(value, "proofs", minimum: 1)
      statuses = proofs.map { |proof| validate_proof(proof) }
      ids = proofs.map { |proof| proof.fetch("id") }
      raise Error, "duplicate proof ID" unless ids.uniq == ids

      statuses
    end

    def validate_status(data, statuses)
      status = if statuses.all? { |value| value == "verified" }
                 "verified"
               else
                 "failed"
               end
      raise Error, "RED status does not match results" unless
        data["status"] == status
    end

    def validate_proof(proof)
      item = Validation.object(proof, "proof")
      validate_proof_identity(item)
      status = item.fetch("status")
      validate_proof_status(status)
      status == "verified" ? verify_result(item) : validate_failure(item)
      status
    end

    def validate_proof_identity(item)
      Validation.string(item.fetch("id"), "proof ID")
      tests = Validation.array(item.fetch("tests"), "tests", minimum: 1)
      tests.each { |path| Validation.path(path, "test path") }
      raise Error, "duplicate test path" unless tests.uniq == tests

      target = Validation.object(item.fetch("known_bad"), "known_bad")
      Validation.repository(target.fetch("repository"), "target repository")
      Validation.revision(target.fetch("revision"), "target revision")
    end

    def validate_proof_status(status)
      valid = %w[verified failed].include?(status)
      raise Error, "invalid proof status" unless valid
    end

    def validate_failure(proof)
      present = proof.key?("error") || proof.key?("observed")
      raise Error, "failed proof has no diagnostic" unless present

      Validation.string(proof["error"], "proof error") if proof.key?("error")
      observed(proof["observed"]) if proof.key?("observed")
    end

    def verify_result(proof)
      expected = ProofManifest.expected(proof.fetch("expected"))
      result = observed(proof.fetch("observed"))
      %w[process_exit_code tests_total tests_failed].each do |key|
        raise Error, "RED #{key} differs" unless result[key] == expected[key]
      end
      expected.fetch("failure_contains").each do |part|
        found = result["failure_messages"].any? { |msg| msg.include?(part) }
        raise Error, "failure fragment absent: #{part}" unless found
      end
    end

    def observed(value)
      item = Validation.object(value, "observed")
      Validation.integer(item.fetch("process_exit_code"), "exit code")
      total = Validation.integer(item.fetch("tests_total"), "tests_total")
      failed = Validation.integer(item.fetch("tests_failed"), "tests_failed")
      raise Error, "failures exceed tests" if failed > total

      messages = Validation.array(item.fetch("failure_messages"), "messages")
      messages.each { |msg| Validation.string(msg, "failure message") }
      item
    end
  end
end
