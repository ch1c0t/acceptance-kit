# frozen_string_literal: true

require_relative "../manifest/proof"

module AcceptanceKit
  # Validates evidence documenting known-bad implementation test results.
  module RedEvidence
    module_function

    def validate(data)
      raise Error, "wrong RED evidence schema" unless
        data["schema"] == "acceptance.red.v1"

      EvidenceCommon.repository(data, "project")
      suite = EvidenceCommon.pinned(data, "suite")
      change = EvidenceCommon.change(data)
      same = change["repository"] == suite["repository"]
      same &&= change["revision"] == suite["revision"]
      raise Error, "RED change must pin the suite revision" unless same

      EvidenceCommon.run(data)
      proofs = Validation.array(data.fetch("proofs"), "proofs", minimum: 1)
      statuses = proofs.map { |proof| validate_proof(proof) }
      ids = proofs.map { |proof| proof.fetch("id") }
      raise Error, "duplicate proof ID" unless ids.uniq == ids

      status = if statuses.all? { |value| value == "verified" }
                 "verified"
               else
                 "failed"
               end
      raise Error, "RED status does not match results" unless
        data["status"] == status

      data
    end

    def validate_proof(proof)
      item = Validation.object(proof, "proof")
      Validation.string(item.fetch("id"), "proof ID")
      tests = Validation.array(item.fetch("tests"), "tests", minimum: 1)
      tests.each { |path| Validation.path(path, "test path") }
      raise Error, "duplicate test path" unless tests.uniq == tests

      target = Validation.object(item.fetch("known_bad"), "known_bad")
      Validation.repository(target.fetch("repository"), "target repository")
      Validation.revision(target.fetch("revision"), "target revision")
      status = item.fetch("status")
      raise Error, "invalid proof status" unless
        %w[verified failed].include?(status)

      status == "verified" ? verify_result(item) : validate_failure(item)
      status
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
