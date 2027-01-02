# frozen_string_literal: true

require "json"

module AcceptanceKit
  # Loads and validates the proof list emitted by a pinned runner.
  class ReproductionProofEvidence
    def initialize(workspace)
      @workspace = workspace
    end

    def read
      return [] unless File.file?(path)

      parse(File.read(path))
    end

    private

    def parse(source)
      document = JSON.parse(source)
      valid = document.is_a?(Hash) && document["proofs"].is_a?(Array)
      raise Error, "proof evidence has an invalid structure" unless valid

      document.fetch("proofs")
    rescue JSON::ParserError => e
      raise Error, "proof evidence is invalid JSON: #{e.message}"
    end

    def path
      File.join(@workspace.path, "acceptance-suite", "build",
                "acceptance.red-evidence.json")
    end
  end
end
