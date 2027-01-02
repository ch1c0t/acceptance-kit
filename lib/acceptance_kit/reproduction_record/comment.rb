# frozen_string_literal: true

module AcceptanceKit
  # Checks GitHub authorship, immutability, and comment identity.
  class ReproductionRecordComment
    Record = Struct.new(:body, :head, :digest, keyword_init: true)

    def initialize(locator, comment)
      @locator = locator
      @comment = Validation.object(comment, "GitHub comment")
    end

    def call
      verify_author
      verify_unchanged
      verify_permalink
      extract_record
    rescue KeyError => e
      raise Error, "incomplete GitHub comment: #{e.key}"
    end

    private

    def verify_author
      user = Validation.object(@comment.fetch("user"), "comment author")
      raise Error, "record was not published by GitHub Actions" unless
        user.fetch("login") == "github-actions[bot]"
    end

    def verify_unchanged
      created = Validation.string(@comment.fetch("created_at"), "created_at")
      updated = Validation.string(@comment.fetch("updated_at"), "updated_at")
      raise Error, "reproduction record has been edited" unless created == updated
    end

    def verify_permalink
      id = Validation.integer(@comment.fetch("id"), "comment ID", minimum: 1)
      raise Error, "comment ID differs from permalink" unless
        id == @locator.comment_id

      path = "/repos/#{@locator.repository}/issues/#{@locator.pull_request}"
      raise Error, "comment belongs to another pull request" unless
        @comment.fetch("issue_url") == "https://api.github.com#{path}"

      raise Error, "comment permalink differs" unless
        @comment.fetch("html_url") == comment_url(id)
    end

    def comment_url(id)
      "https://github.com/#{@locator.repository}/pull/" \
        "#{@locator.pull_request}#issuecomment-#{id}"
    end

    def extract_record
      body = Validation.string(@comment.fetch("body"), "comment body")
      raise Error, "not an immutable RED reproduction record" unless
        body.include?("## Immutable RED reproduction record")

      head = marker_head(body)
      labels = field_values(body, "Suite head")
      digests = field_values(body, "Script SHA-256")
      validate_record_fields(head, labels, digests)
      validate_summary(body)
      Record.new(body: body, head: head, digest: digests.first)
    end

    def marker_head(body)
      prefix = "<!-- acceptance-kit-red-proof-head:"
      markers = body.lines.filter_map do |line|
        next unless line.start_with?(prefix)

        line.delete_prefix(prefix).delete_suffix(" -->\n").delete_suffix(" -->")
      end
      raise Error, "invalid immutable RED reproduction record" unless
        markers.one?

      Validation.revision(markers.first, "suite head")
    end

    def field_values(body, label)
      prefix = "**#{label}:** \x60"
      body.lines.filter_map do |line|
        next unless line.start_with?(prefix)

        line.delete_prefix(prefix).delete_suffix("\x60\n")
          .delete_suffix("\x60")
      end
    end

    def validate_record_fields(head, labels, digests)
      valid = labels.one? && digests.one? && labels.first == head
      valid &&= valid_field?(labels.first, [40, 64]) if labels.one?
      valid &&= valid_field?(digests.first, [64]) if digests.one?
      raise Error, "invalid immutable RED reproduction record" unless valid
    end

    def valid_field?(value, lengths)
      lengths.include?(value.length) && value.match?(/\A[0-9a-f]+\z/)
    end

    def validate_summary(body)
      summaries = [
        "<summary>Compact Ruby reproduction launcher</summary>",
        "<summary>Standalone Ruby reproducer</summary>"
      ]
      raise Error, "invalid immutable RED reproduction record" unless
        summaries.any? { |summary| body.include?(summary) }
    end
  end
end
