# frozen_string_literal: true

require "json"
require "net/http"
require "uri"

module AcceptanceKit
  # Fetches a permanent GitHub RED record without a CLI dependency.
  class GitHubCommentFetcher
    PAGE_SIZE = 100
    MAX_COMMENT_PAGES = 100
    RECORD_MARKER = "<!-- acceptance-kit-red-proof-head:"
    RECORD_HEADING = "## Immutable RED reproduction record"

    def initialize(http: Net::HTTP)
      @http = http
    end

    def call(locator)
      return fetch_comment(locator) if locator.comment_id

      find_record(locator)
    end

    private

    def fetch_comment(locator)
      parse_response(request(comment_uri(locator)))
    end

    def find_record(locator)
      matches = comments(locator).select do |comment|
        record_for_head?(comment, locator.head_sha)
      end
      raise Error, "no permanent record found for suite head" if matches.empty?
      raise Error, "multiple permanent records found for suite head" unless
        matches.one?

      matches.first
    end

    def record_for_head?(comment, head)
      user = comment.fetch("user", {}).fetch("login", "")
      body = comment.fetch("body", "")
      user == "github-actions[bot]" &&
        body.include?("#{RECORD_MARKER}#{head} -->") &&
        body.include?(RECORD_HEADING)
    end

    def comments(locator)
      records = []
      1.upto(MAX_COMMENT_PAGES) do |page|
        items = comments_page(locator, page)
        records.concat(items)
        return records if items.length < PAGE_SIZE
      end
      raise Error, "too many GitHub comment pages"
    end

    def comments_page(locator, page)
      response = request(comments_uri(locator, page))
      items = parse_response(response)
      raise Error, "GitHub comments response must be an array" unless
        items.is_a?(Array)

      items
    end

    def comments_uri(locator, page)
      uri = URI(
        "https://api.github.com/repos/#{locator.repository}/issues/" \
        "#{locator.pull_request}/comments"
      )
      uri.query = URI.encode_www_form(per_page: PAGE_SIZE, page: page)
      uri
    end

    def comment_uri(locator)
      URI(
        "https://api.github.com/repos/#{locator.repository}/issues/" \
        "comments/#{locator.comment_id}"
      )
    end

    def request(uri)
      perform_request(uri, build_request(uri))
    end

    def parse_response(response)
      raise Error, "GitHub comment lookup failed (HTTP #{response.code})" unless
        response.code.to_i == 200

      JSON.parse(response.body)
    rescue JSON::ParserError => e
      raise Error, "GitHub comment API returned invalid JSON: #{e.message}"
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
        uri.host, uri.port,
        use_ssl: true,
        open_timeout: 10,
        read_timeout: 30
      ) { |http| http.request(request) }
    end
  end
end
