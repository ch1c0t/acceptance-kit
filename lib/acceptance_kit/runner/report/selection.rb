# frozen_string_literal: true

require_relative "formatting"

module AcceptanceKit
  # Renders selected proof counts and paths without matching acceptance tests.
  module ReportSelection
    module_function

    def lines(selected, missing)
      return empty_selection if selected.empty? && missing.empty?

      ["Selected proofs: #{selected.size}", *missing_paths(missing), ""]
    end

    def empty_selection
      ["No registered acceptance tests changed.", ""]
    end

    def missing_paths(paths)
      paths.map do |path|
        "- FAIL: no proof for #{ReportFormatting.inline(path)}"
      end
    end
  end
end
