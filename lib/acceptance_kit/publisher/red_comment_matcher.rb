# frozen_string_literal: true

module AcceptanceKit
  # Identifies this publisher's comments, including supported legacy comments.
  class RedCommentMatcher
    BOT_LOGIN = "github-actions[bot]"

    def initialize(marker:)
      @marker = marker
    end

    def call(item)
      author = item.fetch("user", {}).fetch("login", "")
      body = item.fetch("body", "")
      author == BOT_LOGIN &&
        (body.include?(@marker) || legacy_comment?(body))
    end

    def legacy_comment?(body)
      legacy_markers.all? { |fragment| body.include?(fragment) }
    end

    def legacy_markers
      [
        "## Interpretation", "## Phase status", "## Evidence links",
        "- RED proof:", "- Tested commit:"
      ]
    end
  end
end
