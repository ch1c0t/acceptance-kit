# frozen_string_literal: true

require "cgi"

module AcceptanceKit
  # Renders the mutable summary comment for the latest RED proof run.
  class RedCommentRenderer
    Options = Struct.new(
      :head, :reproducer_url, :bundle_url, :archive_comment_url,
      :source_archive_url, keyword_init: true
    )
    REPORT_LIMIT = 40_000
    REPRODUCER_ARTIFACT_NAME = "acceptance.red-reproduce.rb"

    def initialize(marker:, report:)
      @marker = marker
      @report = report
    end

    def render(data, options)
      run = data.fetch("run")
      lines = header(data, run, options.head)
      lines.concat(reproduction_links(options))
      lines.concat(known_bad_links(data.fetch("proofs")))
      lines.concat(report_section)
      lines.join("\n")
    end

    def render_archive(data, options)
      RedArchiveCommentRenderer.new.render(data, options)
    end

    private

    def reproduction_links(options)
      links = reproduction_link_items(options)
      return [] if links.empty?

      ["", "### Reproduce", *links, ""]
    end

    def reproduction_link_items(options)
      [
        link("Immutable proof-run record", options.archive_comment_url),
        link("Pinned source archive and complete proof bundle",
             options.source_archive_url),
        link("Download standalone Ruby reproducer", options.reproducer_url),
        link("Download complete evidence bundle (ZIP)", options.bundle_url)
      ].compact
    end

    def link(label, url)
      "- [#{label}](#{url})" if url
    end

    def header(data, run, head)
      lines = [
        @marker, "## Acceptance test RED proof", "",
        "**Result:** #{data.fetch("status").upcase}", "",
        "**Suite revision:** #{head}"
      ]
      lines << run_link(run) if run["url"]
      lines.concat(kit_revision(run))
      lines
    end

    def run_link(run)
      "- [Workflow run #{run.fetch("id")}](#{run.fetch("url")})"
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
