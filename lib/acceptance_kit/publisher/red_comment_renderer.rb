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
               archive_url: nil, artifact_name: nil)
      run = data.fetch("run")
      lines = header(data, run, head)
      lines.concat(reproduction_links(
        reproducer_url, bundle_url, archive_url
      ))
      lines.concat(reproduction_commands(
        data, run, archive_url, bundle_url, artifact_name
      ))
      lines.concat(known_bad_links(data.fetch("proofs")))
      lines.concat(report_section)
      lines.join("\n")
    end

    def render_archive(head:, marker:, reproducer:, reproducer_sha256:,
                       repository:, pull_request:)
      escaped = CGI.escapeHTML(reproducer)
      return if escaped.bytesize > ARCHIVE_SCRIPT_LIMIT

      lines = archive_header(
        marker, head, reproducer_sha256, repository, pull_request
      )
      lines.concat(["<pre>#{escaped}</pre>", "", "</details>", ""])
      lines.join("\n")
    end

    def archive_header(marker, head, digest, repository, pull_request)
      url = "https://github.com/#{repository}/pull/#{pull_request}"
      [
        marker, "## Immutable RED reproduction record", "",
        "**Suite head:** `#{head}`", "",
        "**Script SHA-256:** `#{digest}`", "",
        "Extract the script and verify its digest before execution.",
        "The script still requires its pinned Git sources.",
        "", "### Reproduce this permanent record", "",
        "Install a compatible Acceptance Kit:", "",
        "~~~sh",
        "gem install acceptance-kit -v \">= #{VERSION}\"",
        "~~~", "",
        "Verify the record without executing it:", "",
        "~~~sh",
        "acceptance-kit reproduce --record #{url} --head #{head}",
        "~~~", "",
        "Execute the independently pinned RED proof:", "",
        "~~~sh",
        "acceptance-kit reproduce --record #{url} --head #{head} --yes",
        "~~~", "", "<details>",
        "<summary>Compact Ruby reproduction launcher</summary>", ""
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

    def reproduction_commands(data, run, archive_url, bundle_url, artifact_name)
      commands = []
      if archive_url
        commands.concat(record_commands(archive_url))
      end
      if bundle_url
        commands.concat(bundle_commands(
          data.fetch("suite").fetch("repository"),
          run.fetch("id"), artifact_name
        ))
      end
      commands
    end

    def record_commands(archive_url)
      [
        "Verify the permanent record without executing it:", "",
        "~~~sh", "gem install acceptance-kit -v \">= #{VERSION}\"",
        "acceptance-kit reproduce --record #{archive_url}", "~~~", "",
        "Replay the pinned RED proof:", "",
        "~~~sh",
        "acceptance-kit reproduce --record #{archive_url} --yes",
        "~~~", ""
      ]
    end

    def bundle_commands(repository, run_id, artifact_name)
      [
        "Replay and compare the complete CI evidence bundle:", "",
        "~~~sh",
        "gh run download #{run_id} --repo #{repository} " \
        "--name #{artifact_name} --dir red-proof",
        "acceptance-kit reproduce --artifact-dir red-proof",
        "~~~", ""
      ]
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
