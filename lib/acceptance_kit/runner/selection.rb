# frozen_string_literal: true

module AcceptanceKit
  # Selects registered proofs based on the paths changed in a revision range.
  module Selection
    Result = Struct.new(:proofs, :missing, :broad)

    def self.call(paths, manifest)
      rules = manifest.fetch("selection")
      broad = (rules.fetch("shared_paths") +
        rules.fetch("manifest_paths")).any? do |rule|
        paths.any? { |path| matches?(path, rule) }
      end
      tests = paths.select do |path|
        rules.fetch("test_roots").any? { |root| path.start_with?(root) }
      end
      known = manifest.fetch("proofs").flat_map { |p| p.fetch("tests") }
      missing = broad ? [] : tests - known
      selected = if broad
                   manifest.fetch("proofs")
                 else
                   manifest.fetch("proofs").select do |proof|
                     (proof.fetch("tests") & tests).any?
                   end
                 end
      Result.new(selected, missing, broad)
    end

    def self.matches?(path, rule)
      rule.end_with?("/") ? path.start_with?(rule) : path == rule
    end
  end
end
