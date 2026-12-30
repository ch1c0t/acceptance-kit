module AcceptanceKit
  module ProofManifest
    module_function

    def validate_all(proofs, roots)
      seen = []
      Validation.array(proofs, "proofs").each do |proof|
        id = validate(proof, roots)
        raise Error, "duplicate proof ID: #{id}" if seen.include?(id)
        seen << id
      end
    end

    def validate(proof, roots)
      proof = Validation.object(proof, "proof")
      id = Validation.string(proof.fetch("id"), "proof ID")
      valid = id.match?(/\A[a-z0-9][a-z0-9._-]*\z/)
      raise Error, "invalid proof ID" unless valid
      Validation.string(proof.fetch("description"), "description")
      tests = Validation.array(proof.fetch("tests"), "tests", minimum: 1)
      tests.each { |path| Validation.path(path, "test path") }
      valid = tests.all? { |path| roots.any? { |root| path.start_with?(root) } }
      raise Error, "test path is outside test roots" unless valid
      raise Error, "duplicate test path" unless tests.uniq == tests
      target(proof.fetch("known_bad"))
      expected(proof.fetch("expected"))
      id
    end

    def target(value)
      item = Validation.object(value, "known_bad")
      Validation.repository(item.fetch("repository"), "target repository")
      Validation.revision(item.fetch("revision"), "target revision")
      commands(item.fetch("prepare", []), "prepare")
      commands(item.fetch("build"), "build", minimum: 1)
      Validation.path(item.fetch("artifact"), "artifact")
    end

    def commands(value, name, minimum: 0)
      Validation.array(value, name, minimum: minimum).each do |step|
        Validation.array(step, "#{name} command", minimum: 1).each do |arg|
          Validation.string(arg, "#{name} argument")
        end
      end
    end

    def expected(value)
      item = Validation.object(value, "expected")
      code = item.fetch("process_exit_code")
      raise Error, "expected exit code must be nonzero" unless code.is_a?(Integer) && !code.zero?
      total = Validation.integer(item.fetch("tests_total"), "tests_total", minimum: 1)
      failed = Validation.integer(item.fetch("tests_failed"), "tests_failed", minimum: 1)
      raise Error, "failures exceed tests" if failed > total
      parts = Validation.array(item.fetch("failure_contains"), "fragments", minimum: 1)
      parts.each { |part| Validation.string(part, "failure fragment") }
      item
    end
  end
end
