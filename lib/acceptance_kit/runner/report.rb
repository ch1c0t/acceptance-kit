require "fileutils"

module AcceptanceKit
  module MarkdownReport
    module_function

    def write(path, base, head, changes, selected, missing, results)
      FileUtils.mkdir_p(File.dirname(path))
      File.write(path, render(base, head, changes, selected, missing, results))
    end

    def render(base, head, changes, selected, missing, results)
      lines = ["# RED proof report", "", "Base: \`#{base}\`",
        "Head: \`#{head}\`", "", "Changed paths: #{changes.size}", ""]
      lines.concat(selection(selected, missing))
      results.each { |proof| lines.concat(proof_lines(proof)) }
      lines.join("\n") + "\n"
    end

    def selection(selected, missing)
      return ["No registered acceptance tests changed.", ""] if
        selected.empty? && missing.empty?
      lines = ["Selected proofs: #{selected.size}"]
      missing.each { |path| lines << "- FAIL: no proof for \`#{path}\`" }
      lines << ""
      lines
    end

    def proof_lines(proof)
      status = proof.fetch("status").upcase
      lines = ["## #{proof.fetch("id")}", "", "**#{status}**"]
      lines << proof["error"] if proof["error"]
      lines << ""
      lines
    end
  end
end
