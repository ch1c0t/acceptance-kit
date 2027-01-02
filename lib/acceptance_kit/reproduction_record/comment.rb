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
      "https://github.com/#{@locator.repository}/pull/"         "#{@locator.pull_request}#issuecomment-#{id}"
    end

    def extract_record
      body = Validation.string(@comment.fetch("body"), "comment body")
      raise Error, "not an immutable RED reproduction record" unless
        body.include?("## Immutable RED reproduction record")

      heads = body.scan(/<!-- acceptance-kit-red-proof-head:([a-f0-9]{40,64}) -->/)
      labels = body.scan(/**Suite head:** `([a-f0-9]{40,64})`/)
      digests = body.scan(/**Script SHA-256:** `([a-f0-9]{64})`/)
      validate_record_body(body, heads, labels, digests)
      Record.new(body: body, head: heads.first.first,
                 digest: digests.first.first)
    end

    def validate_record_body(body, heads, labels, digests)
      valid_fields = heads.one? && labels.one? && digests.one?
      valid_heads = valid_fields && heads.first == labels.first
      raise Error, "invalid immutable RED reproduction record" unless
        valid_heads

      validate_summary(body)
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
