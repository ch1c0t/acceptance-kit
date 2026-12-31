# frozen_string_literal: true

require "cgi"

module AcceptanceKit
  # Renders a RED proof comment and safely embeds its report.
  class RedCommentRenderer
    REPORT_LIMIT = 40_000

    def initialize(marker:, report:)
      @marker = marker
      @report = report
    end

    def render(data, head:)
      run = data.fetch("run")
      lines = header(data, run, head)
      lines.concat(known_bad_links(data.fetch("proofs")))
      lines.concat(report_section)
      lines.join("\n")
    end

    def header(data, run, head)
      lines = [
        @marker, "## Acceptance test RED proof", "",
        "**Result:** #{data.fetch("status").upcase}", "",
        "**Suite revision:** #{head}"
      ]
      lines << "**Run:** [#{run.fetch("id")}](#{run["url"]})" if run["url"]
      lines.concat(kit_revision(run))
      lines
    end

    def kit_revision(run)
      return [] unless run["kit_revision"]

      revision = run.fetch("kit_revision")
      url = "https://github.com/ch1c0t/acceptance-kit/commit/#{revision}"
      ["**Acceptance Kit:** [#{revision}](#{url})"]
    end

    def known_bad_links(proofs)
      return [] if proofs.empty?

      ["", "### Known-bad implementation revisions"] +
        proofs.map { |proof| known_bad_link(proof) }
    end

    def known_bad_link(proof)
      target = proof.fetch("known_bad")
      repository = target.fetch("repository")
      revision = target.fetch("revision")
      url = "https://github.com/#{repository}/commit/#{revision}"
      "- #{proof.fetch("id")}: [#{repository}@#{revision}](#{url})"
    end

    def report_section
      ["", "<details>", "<summary>Proof report</summary>",
       "", "<pre>#{safe_report}</pre>", "", "</details>", ""]
    end

    def safe_report
      report = File.file?(@report) ? File.read(@report) : ""
      truncated = report.length > REPORT_LIMIT
      report = report[0, REPORT_LIMIT]
      report += "\n[report truncated]" if truncated
      CGI.escapeHTML(report)
    end
  end
end
