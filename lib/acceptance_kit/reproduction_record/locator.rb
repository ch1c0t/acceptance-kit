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
      path = uri.path.match(%r{\A/([^/]+/[^/]+)/pull/([1-9]\d*)\z})
      comment = uri.fragment&.match(/\Aissuecomment-([1-9]\d*)\z/)
      valid = uri.scheme == "https" && uri.host == "github.com"
      valid &&= uri.port == 443 && uri.userinfo.nil? && uri.query.nil?
      raise Error, "expected a GitHub pull-request comment URL" unless
        valid && path && comment

      Validation.repository(path[1], "record repository")
      Locator.new(
        repository: path[1], pull_request: path[2].to_i,
        comment_id: comment[1].to_i
      )
    rescue URI::InvalidURIError => error
      raise Error, "invalid reproduction record URL: #{error.message}"
    end
  end
end
