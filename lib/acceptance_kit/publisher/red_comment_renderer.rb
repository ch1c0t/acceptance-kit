# frozen_string_literal: true

require "cgi"

module AcceptanceKit
  # Renders durable per-head records and the latest RED proof summary.
  class RedCommentRenderer
    REPORT_LIMIT = 40_000
    ARCHIVE_COMMENT_LIMIT = 65_000
    REPRODUCER_ARTIFACT_NAME = "acceptance.red-reproduce.rb"

    def initialize(marker:, report:)
      @marker = marker
      @report = report
    end

    def render(data, head:, reproducer_url: nil, bundle_url: nil,
               archive_comment_url: nil, source_archive_url: nil)
      run = data.fetch("run")
      lines = header(data, run, head)
      lines.concat(reproduction_links(
        reproducer_url, bundle_url, archive_comment_url, source_archive_url
      ))
      lines.concat(known_bad_links(data.fetch("proofs")))
      lines.concat(report_section)
      lines.join("\n")
    end

    def render_archive(data, head:, marker:, script:, script_sha256:,
                       source_archive_url:, source_archive_sha256:)
      run = data.fetch("run")
      repository = data.fetch("suite").fetch("repository")
      base = data.fetch("suite").fetch("base_revision")
      lines = [
        marker, "## Immutable RED proof record", "",
        "**Result:** #{data.fetch("status").upcase}", "",
        "**Suite:** #{repository}",
        "**Base revision:** [#{base}](https://github.com/#{repository}/commit/#{base})",
        "**Suite revision:** [#{head}](https://github.com/#{repository}/commit/#{head})",
        "**Workflow run:** #{run.fetch("id")}",
        "**Workflow attempt:** #{run.fetch("attempt")}"
      ]
      lines.concat(kit_revision(run))
      lines.concat(known_bad_links(data.fetch("proofs")))
      if source_archive_url || source_archive_sha256
        lines << ""
      end
      if source_archive_url
        lines << "- [Pinned source archive and complete proof bundle](#{source_archive_url})"
      end
      if source_archive_sha256
        lines << "**Source archive SHA-256:** #{source_archive_sha256}"
      end
      lines << "**Reproducer SHA-256:** #{script_sha256}"
      lines.concat(script_section(script))
      body = lines.join("\n")
      raise Error, "immutable RED comment exceeds GitHub's size limit" if
        body.bytesize > ARCHIVE_COMMENT_LIMIT

      body
    end

    def reproduction_links(reproducer_url, bundle_url, archive_comment_url,
                           source_archive_url)
      links = []
      links << "- [Immutable proof-run record](#{archive_comment_url})" if
        archive_comment_url
      links << "- [Pinned source archive and complete proof bundle](#{source_archive_url})" if
        source_archive_url
      links << "- [Download standalone Ruby reproducer](#{reproducer_url})" if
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

    def script_section(path)
      source = File.read(path)
      ["", "<details>",
       "<summary>Standalone Ruby reproducer (copy and save as acceptance.red-reproduce.rb)</summary>",
       "", "<pre><code>#{CGI.escapeHTML(source)}</code></pre>",
       "", "</details>", ""]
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
