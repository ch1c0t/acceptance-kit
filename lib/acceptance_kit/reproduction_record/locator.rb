# frozen_string_literal: true

require "uri"

module AcceptanceKit
  # Resolves a GitHub pull-request comment permalink to its API identity.
  class ReproductionRecordLocator
    Locator = Struct.new(
      :repository, :pull_request, :comment_id, keyword_init: true
    )

    def initialize(url)
      @url = url
    end

    def call
      uri = URI.parse(@url)
      matches = url_matches(uri)
      raise Error, "expected a GitHub pull-request comment URL" unless matches

      build_locator(*matches)
    rescue URI::InvalidURIError => e
      raise Error, "invalid reproduction record URL: #{e.message}"
    end

    private

    def url_matches(uri)
      return unless github_url?(uri)

      path = uri.path.match(%r{\A/([^/]+/[^/]+)/pull/([1-9]\d*)\z})
      comment = uri.fragment&.match(/\Aissuecomment-([1-9]\d*)\z/)
      [path, comment] if path && comment
    end

    def github_url?(uri)
      uri.scheme == "https" && uri.host == "github.com" &&
        uri.port == 443 && uri.userinfo.nil? && uri.query.nil?
    end

    def build_locator(path, comment)
      repository = Validation.repository(path[1], "record repository")
      Locator.new(
        repository: repository, pull_request: path[2].to_i,
        comment_id: comment[1].to_i
      )
    end
  end
end
