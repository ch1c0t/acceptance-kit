# frozen_string_literal: true

module AcceptanceKit
  # Validates configured proof definitions and their known-bad fixtures.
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
      item = Validation.object(proof, "proof")
      id = Validation.string(item.fetch("id"), "proof ID")
      raise Error, "invalid proof ID" unless
        id.match?(/\A[a-z0-9][a-z0-9._-]*\z/)

      Validation.string(item.fetch("description"), "description")
      tests(item.fetch("tests"), roots)
      target(item.fetch("known_bad"))
      expected(item.fetch("expected"))
      id
    end

    def tests(value, roots)
      paths = Validation.array(value, "tests", minimum: 1)
      paths.each { |path| Validation.path(path, "test path") }
      valid = paths.all? { |path| roots.any? { |root| path.start_with?(root) } }
      raise Error, "test path is outside test roots" unless valid
      raise Error, "duplicate test path" unless paths.uniq == paths
    end

    def target(value)
      item = Validation.object(value, "known_bad")
      Validation.repository(item.fetch("repository"), "target repository")
      Validation.revision(item.fetch("revision"), "target revision")
      clone_url(item["clone_url"]) if item.key?("clone_url")
      commands(item.fetch("prepare", []), "prepare")
      commands(item.fetch("build"), "build", minimum: 1)
      Validation.path(item.fetch("artifact"), "artifact")
    end

    def clone_url(value)
      valid = value.is_a?(String) && value.match?(%r{\A(?:https|ssh)://})
      raise Error, "clone_url must use HTTPS or SSH" unless valid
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
      validate_exit_code(item.fetch("process_exit_code"))
      validate_failure_counts(item)
      validate_failure_fragments(item)
      item
    end

    def validate_exit_code(value)
      valid = value.is_a?(Integer) && !value.zero?
      raise Error, "expected exit code must be nonzero" unless valid
    end

    def validate_failure_counts(item)
      total = Validation.integer(item.fetch("tests_total"), "tests_total",
                                 minimum: 1)
      failed = Validation.integer(item.fetch("tests_failed"), "tests_failed",
                                  minimum: 1)
      raise Error, "failures exceed tests" if failed > total
    end

    def validate_failure_fragments(item)
      parts = Validation.array(item.fetch("failure_contains"), "fragments",
                               minimum: 1)
      parts.each { |part| Validation.string(part, "failure fragment") }
    end
  end
end
