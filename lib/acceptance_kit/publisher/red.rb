# frozen_string_literal: true

require "cgi"
require_relative "../evidence"

module AcceptanceKit
  # Publishes validated RED proof evidence as a managed pull request comment.
  class RedPublisher
    MARKER = "<!-- acceptance-kit-red-proof -->"
    BOT_LOGIN = "github-actions[bot]"
    REPORT_LIMIT = 40_000

    def initialize(api:, repository:, pull_request:, head:, run_id:,
                   evidence:, report:, marker: MARKER)
      @api = api
      @repository = repository
      @pull_request = Integer(pull_request)
      @head = head
      @run_id = run_id.to_s
      @evidence = evidence
      @report = report
      @marker = marker
      valid = @pull_request.positive? && !@run_id.empty? &&
              !@marker.empty?
      raise Error, "invalid RED publication identity" unless valid

      Validation.repository(@repository, "publication repository")
      Validation.revision(@head, "publication head")
    rescue ArgumentError
      raise Error, "pull request number must be positive"
    end

    def call
      return "SKIPPED: evidence missing" unless File.file?(@evidence)

      data = Evidence.load(@evidence)
      validate_identity(data)
      current = @api.pull_request_head(@repository, @pull_request)
      return "SKIPPED: stale PR head" unless current == @head

      publish(data)
      "PUBLISHED"
    end

    def validate_identity(data)
      suite = data.fetch("suite")
      change = data.fetch("change")
      run = data.fetch("run")
      valid = [suite, change].all? do |item|
        item.fetch("repository") == @repository &&
          item.fetch("revision") == @head
      end
      raise Error, "evidence does not match the requested PR head" unless
        valid
      raise Error, "evidence run ID does not match" unless
        run.fetch("id").to_s == @run_id
    end

    def publish(data)
      body = render(data)
      matches = @api.comments(@repository, @pull_request).select do |item|
        red_comment?(item)
      end
      if matches.empty?
        @api.create_comment(@repository, @pull_request, body)
        return
      end
      existing, *duplicates = matches
      @api.update_comment(@repository, existing.fetch("id"), body)
      duplicates.each do |item|
        @api.delete_comment(@repository, item.fetch("id"))
      end
    end

    def render(data)
      run = data.fetch("run")
      status = data.fetch("status").upcase
      lines = [@marker, "## Acceptance test RED proof", "",
               "**Result:** #{status}", "", "**Suite revision:** #{@head}"]
      lines << "**Run:** [#{run.fetch("id")}](#{run["url"]})" if run["url"]
      if run["kit_revision"]
        revision = run.fetch("kit_revision")
        url = "https://github.com/ch1c0t/acceptance-kit/commit/#{revision}"
        lines << "**Acceptance Kit:** [#{revision}](#{url})"
      end
      lines.concat(known_bad_links(data.fetch("proofs")))
      lines.concat(["", "<details>", "<summary>Proof report</summary>",
                    "", "<pre>#{safe_report}</pre>", "", "</details>", ""])
      lines.join("\n")
    end

    def known_bad_links(proofs)
      return [] if proofs.empty?

      lines = ["", "### Known-bad implementation revisions"]
      proofs.each do |proof|
        target = proof.fetch("known_bad")
        repository = target.fetch("repository")
        revision = target.fetch("revision")
        url = "https://github.com/#{repository}/commit/#{revision}"
        link = "[#{repository}@#{revision}](#{url})"
        lines << "- #{proof.fetch("id")}: #{link}"
      end
      lines
    end

    private

    def red_comment?(item)
      author = item.fetch("user", {}).fetch("login", "")
      body = item.fetch("body", "")
      author == BOT_LOGIN &&
        (body.include?(@marker) || legacy_red_comment?(body))
    end

    def legacy_red_comment?(body)
      [
        "## Interpretation",
        "## Phase status",
        "## Evidence links",
        "- RED proof:",
        "- Tested commit:"
      ].all? { |fragment| body.include?(fragment) }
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
