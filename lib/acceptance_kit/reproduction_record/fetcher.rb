# frozen_string_literal: true

require "json"
require "net/http"
require "uri"

module AcceptanceKit
  # Fetches one public GitHub issue comment without a CLI dependency.
  class GitHubCommentFetcher
    def initialize(http: Net::HTTP)
      @http = http
    end

    def call(locator)
      response = request(locator)
      raise Error, "GitHub comment lookup failed (HTTP #{response.code})" unless
        response.code.to_i == 200

      JSON.parse(response.body)
    rescue JSON::ParserError => e
      raise Error, "GitHub comment API returned invalid JSON: #{e.message}"
    end

    private

    def request(locator)
      uri = comment_uri(locator)
      request = build_request(uri)
      perform_request(uri, request)
    end

    def comment_uri(locator)
      URI("https://api.github.com/repos/#{locator.repository}/issues/comments/#{locator.comment_id}")
    end

    def build_request(uri)
      request = Net::HTTP::Get.new(uri)
      request["Accept"] = "application/vnd.github+json"
      request["User-Agent"] = "acceptance-kit"
      request["X-GitHub-Api-Version"] = "2022-11-28"
      token = ENV["GH_TOKEN"] || ENV["GITHUB_TOKEN"]
      request["Authorization"] = "Bearer #{token}" if token && !token.empty?
      request
    end

    def perform_request(uri, request)
      @http.start(
        uri.host, uri.port, use_ssl: true,
        open_timeout: 10, read_timeout: 30
      ) { |http| http.request(request) }
    end
  end
end
