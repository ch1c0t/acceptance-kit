# frozen_string_literal: true

require "uri"

module AcceptanceKit
  # Resolves a GitHub pull request or comment permalink to a record.
  class ReproductionRecordLocator
    Locator = Struct.new(
      :repository, :pull_request, :comment_id, :head_sha, keyword_init: true
    )

    def initialize(url, head: nil)
      @url = url
      @head = head
    end

    def call
      uri = URI.parse(@url)
      path = pull_request_path(uri)
      comment = comment_fragment(uri)
      validate_selector(comment)
      build_locator(path, comment)
    rescue URI::InvalidURIError => e
      raise Error, "invalid reproduction record URL: #{e.message}"
    end

    private

    def pull_request_path(uri)
      raise invalid_url unless github_url?(uri)

      match = uri.path.match(%r{\A/([^/]+/[^/]+)/pull/([1-9]\d*)\z})
      raise invalid_url unless match

      match
    end

    def github_url?(uri)
      uri.scheme == "https" && uri.host == "github.com" &&
        uri.port == 443 && uri.userinfo.nil? && uri.query.nil?
    end

    def comment_fragment(uri)
      return if uri.fragment.nil?

      match = uri.fragment.match(/\Aissuecomment-([1-9]\d*)\z/)
      raise invalid_url unless match

      match
    end

    def validate_selector(comment)
      if @head
        raise invalid_url if comment

        @head = Validation.revision(@head, "suite head")
      elsif !comment
        raise Error, "a PR URL requires --head to select its record"
      end
    end

    def build_locator(path, comment)
      repository = Validation.repository(path[1], "record repository")
      Locator.new(
        repository: repository, pull_request: path[2].to_i,
        comment_id: comment && comment[1].to_i, head_sha: @head
      )
    end

    def invalid_url
      Error.new("expected a GitHub pull-request comment URL or PR URL with --head")
    end
  end
end
