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
      if @locator.comment_id && id != @locator.comment_id
        raise Error, "comment ID differs from permalink"
      end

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
      validate_selected_head(head)
      validate_summary(body)
      Record.new(body: body, head: head, digest: digests.first)
    end

    def marker_head(body)
      prefix = "<!-- #{RECORD_MARKER}"
      markers = body.lines.filter_map do |line|
        next unless line.start_with?(prefix)

        line.delete_prefix(prefix).delete_suffix(" -->\n").delete_suffix(" -->")
      end
      raise Error, "invalid immutable RED reproduction record" unless
        markers.one?

      Validation.revision(markers.first, "suite head")
    end

    def validate_selected_head(head)
      return unless @locator.head_sha
      raise Error, "suite head differs from selected record" unless
        head == @locator.head_sha
    end

    def field_values(body, label)
      prefix = "**#{label}:** \x60"
      body.lines.filter_map do |line|
        next unless line.start_with?(prefix)

        value = line.delete_prefix(prefix)
        value = value.delete_suffix("\x60\n")
        value.delete_suffix("\x60")
      end
    end

    def validate_record_fields(head, labels, digests)
      raise_invalid_record unless labels.one? && digests.one?
      raise_invalid_record unless labels.first == head

      validate_field(labels.first, [40, 64])
      validate_field(digests.first, [64])
    end

    def validate_field(value, lengths)
      valid = lengths.include?(value.length)
      valid &&= value.match?(/\A[0-9a-f]+\z/)
      raise_invalid_record unless valid
    end

    def raise_invalid_record
      raise Error, "invalid immutable RED reproduction record"
    end

    def validate_summary(body)
      summaries = [
        "<summary>Compact Ruby reproduction launcher</summary>",
        "<summary>Standalone Ruby reproducer</summary>"
      ]
      raise_invalid_record unless
        summaries.any? { |summary| body.include?(summary) }
    end

    RECORD_MARKER = "acceptance-kit-red-proof-head:"
  end
end
