# frozen_string_literal: true

require "cgi"

module AcceptanceKit
  # Renders an immutable proof-run comment with the exact reproducer source.
  class RedArchiveCommentRenderer
    Options = Struct.new(
      :head, :marker, :script, :script_sha256, :source_archive_url,
      :source_archive_sha256, keyword_init: true
    )
    COMMENT_LIMIT = 65_000

    def render(data, options)
      lines = header(data, options)
      lines.concat(reproduction_source(options.script))
      body = lines.join("\n")
      too_large = body.bytesize > COMMENT_LIMIT
      raise Error, "immutable RED comment exceeds GitHub's size limit" if too_large

      body
    end

    private

    def header(data, options)
      suite = data.fetch("suite")
      run = data.fetch("run")
      lines = [
        options.marker, "## Immutable RED proof record", "",
        "**Result:** #{data.fetch("status").upcase}", "",
        "**Suite:** #{suite.fetch("repository")}",
        revision_line("Base", suite.fetch("base_revision"), suite),
        revision_line("Suite", options.head, suite),
        "**Workflow run:** #{run.fetch("id")}",
        "**Workflow attempt:** #{run.fetch("attempt")}"
      ]
      lines.concat(kit_revision(run))
      lines.concat(known_bad_links(data.fetch("proofs")))
      lines.concat(archive_details(options))
      lines
    end

    def revision_line(label, revision, suite)
      repository = suite.fetch("repository")
      url = "https://github.com/#{repository}/commit/#{revision}"
      "**#{label} revision:** [#{revision}](#{url})"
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

    def archive_details(options)
      lines = []
      lines << archive_link(options.source_archive_url) if
        options.source_archive_url
      if options.source_archive_sha256
        lines << "**Source archive SHA-256:** #{options.source_archive_sha256}"
      end
      lines << "**Reproducer SHA-256:** #{options.script_sha256}"
      ["", *lines]
    end

    def archive_link(url)
      "- [Pinned source archive and complete proof bundle](#{url})"
    end

    def reproduction_source(path)
      source = CGI.escapeHTML(File.read(path))
      [
        "", "<details>",
        "<summary>Standalone Ruby reproducer (copy and save as "           "acceptance.red-reproduce.rb)</summary>",
        "", "<pre><code>#{source}</code></pre>", "", "</details>", ""
      ]
    end
  end
end
