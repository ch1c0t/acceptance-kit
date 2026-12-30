require_relative "../manifest/proof"

module AcceptanceKit
  module RedEvidence
    module_function

    def validate(data)
      raise Error, "wrong RED evidence schema" unless data["schema"] == "acceptance.red.v1"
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
      status = statuses.all? { |value| value == "verified" } ? "verified" : "failed"
      raise Error, "RED status does not match proof results" unless data["status"] == status
      data
    end

    def validate_proof(proof)
      proof = Validation.object(proof, "proof")
      id = Validation.string(proof.fetch("id"), "proof ID")
      tests = Validation.array(proof.fetch("tests"), "tests", minimum: 1)
      tests.each { |path| Validation.path(path, "test path") }
      raise Error, "duplicate test path" unless tests.uniq == tests
      target = Validation.object(proof.fetch("known_bad"), "known_bad")
      Validation.repository(target.fetch("repository"), "target repository")
      Validation.revision(target.fetch("revision"), "target revision")
      status = proof.fetch("status")
      raise Error, "invalid proof status" unless %w[verified failed].include?(status)
      if status == "verified"
        verify_result(proof)
      else
        validate_failure(proof)
      end
      status
    end

    def validate_failure(proof)
      present = proof.key?("error") || proof.key?("observed")
      raise Error, "failed proof has no diagnostic" unless present
      Validation.string(proof["error"], "proof error") if proof.key?("error")
    end

    def verify_result(proof)
      expected = ProofManifest.expected(proof.fetch("expected"))
      result = Validation.object(proof.fetch("observed"), "observed")
      %w[process_exit_code tests_total tests_failed].each do |key|
        unless result.fetch(key) == expected[key]
          raise Error, "RED #{key} differs"
        end
      end
      messages = Validation.array(result.fetch("failure_messages"), "messages")
      messages.each { |message| Validation.string(message, "failure message") }
      expected.fetch("failure_contains").each do |fragment|
        found = messages.any? { |message| message.include?(fragment) }
        raise Error, "failure fragment absent: #{fragment}" unless found
      end
    end
  end
end
