# frozen_string_literal: true

require "cgi"

module AcceptanceKit
  # Renders mutable summaries and immutable per-head reproduction records.
  class RedCommentRenderer
    REPORT_LIMIT = 40_000
    ARCHIVE_SCRIPT_LIMIT = 48_000
    REPRODUCER_ARTIFACT_NAME = "acceptance.red-reproduce.rb"
    METADATA_FILE_NAME = "acceptance.red-reproduction.json"

    def initialize(marker:, report:)
      @marker = marker
      @report = report
    end

    def render(data, head:, reproducer_url: nil, bundle_url: nil,
               archive_url: nil)
      run = data.fetch("run")
      lines = header(data, run, head)
      lines.concat(
        reproduction_links(reproducer_url, bundle_url, archive_url)
      )
      lines.concat(known_bad_links(data.fetch("proofs")))
      lines.concat(report_section)
      lines.join("\n")
    end

    def render_archive(head:, marker:, reproducer:,
                       reproducer_sha256:)
      escaped = CGI.escapeHTML(reproducer)
      return if escaped.bytesize > ARCHIVE_SCRIPT_LIMIT

      lines = archive_header(marker, head, reproducer_sha256)
      lines.concat(["<pre>#{escaped}</pre>", "", "</details>", ""])
      lines.join("\n")
    end

    def archive_header(marker, head, digest)
      [
        marker, "## Immutable RED reproduction record", "",
        "**Suite head:** `#{head}`", "",
        "**Script SHA-256:** `#{digest}`", "",
        "Extract the script and verify its digest before execution.",
        "The script still requires its pinned Git sources.",
        "", "<details>", "<summary>Compact Ruby reproduction launcher</summary>", ""
      ]
    end

    def reproduction_links(reproducer_url, bundle_url, archive_url)
      links = []
      links << "- [Permanent per-head reproduction record](#{archive_url})" if
        archive_url
      links << "- [Download compact Ruby reproducer](#{reproducer_url})" if
        reproducer_url
      links << "- [Download complete evidence bundle (ZIP)](#{bundle_url})" if
        bundle_url
      return [] if links.empty?

      ["", "### Reproduce", *links, ""]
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
