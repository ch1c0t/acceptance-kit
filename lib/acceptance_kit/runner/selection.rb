# frozen_string_literal: true

module AcceptanceKit
  # Selects registered proofs based on the paths changed in a revision range.
  module Selection
    Result = Struct.new(:proofs, :missing, :broad)

    def self.call(paths, manifest, proof_id = nil)
      rules = manifest.fetch("selection")
      proofs = manifest.fetch("proofs")
      broad = broad_change?(paths, rules)
      tests = test_paths(paths, rules)
      missing = broad ? [] : missing_tests(tests, proofs)
      selected = selected_proofs(proofs, tests, broad)
      selected = select_one(proofs, selected, proof_id) if proof_id
      Result.new(selected, missing, broad)
    end

    def self.select_one(proofs, selected, proof_id)
      proof = proofs.find { |item| item.fetch("id") == proof_id }
      raise Error, "unknown proof ID: #{proof_id}" unless proof
      raise Error, "proof is not selected by the revision range" unless
        selected.include?(proof)

      [proof]
    end

    def self.broad_change?(paths, rules)
      rules.fetch("shared_paths").concat(rules.fetch("manifest_paths")).any? do |rule|
        paths.any? { |path| matches?(path, rule) }
      end
    end

    def self.test_paths(paths, rules)
      roots = rules.fetch("test_roots")
      paths.select { |path| roots.any? { |root| path.start_with?(root) } }
    end

    def self.missing_tests(tests, proofs)
      known = proofs.flat_map { |proof| proof.fetch("tests") }
      tests - known
    end

    def self.selected_proofs(proofs, tests, broad)
      return proofs if broad

      proofs.select do |proof|
        (proof.fetch("tests") & tests).any?
      end
    end

    def self.matches?(path, rule)
      rule.end_with?("/") ? path.start_with?(rule) : path == rule
    end
  end
end
