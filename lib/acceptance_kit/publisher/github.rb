# frozen_string_literal: true

require "json"
require "open3"

module AcceptanceKit
  # Performs the GitHub API operations used by RED proof publication.
  class GitHubAPI
    def initialize(token:)
      raise Error, "GH_TOKEN is required" if token.to_s.empty?

      @token = token
    end

    def pull_request_head(repository, number)
      request("repos/#{repository}/pulls/#{number}")
        .fetch("head").fetch("sha")
    end

    def comments(repository, number)
      request("repos/#{repository}/issues/#{number}/comments?per_page=100")
    end

    def artifact_download_urls(repository, run_id, names)
      number = numeric_run_id(run_id)
      path = "repos/#{repository}/actions/runs/#{number}/artifacts?per_page=100"
      artifacts = request(path).fetch("artifacts")
      artifact_urls(repository, number, artifacts, names)
    end


    def create_comment(repository, number, body)
      request("repos/#{repository}/issues/#{number}/comments",
              method: "POST", body: body)
    end

    def update_comment(repository, comment_id, body)
      request("repos/#{repository}/issues/comments/#{comment_id}",
              method: "PATCH", body: body)
    end

    def delete_comment(repository, comment_id)
      path = "repos/#{repository}/issues/comments/#{comment_id}"
      execute(["api", path, "--method", "DELETE"])
    end

    private

    def artifact_urls(repository, run_id, artifacts, names)
      artifacts.each_with_object({}) do |artifact, urls|
        name = artifact.fetch("name")
        next unless names.include?(name) && !artifact.fetch("expired", false)

        id = artifact.fetch("id")
        url = "https://github.com/#{repository}/actions/runs/" \
              "#{run_id}/artifacts/#{id}"
        urls[name] = url
      end
    end
    def numeric_run_id(run_id)
      Integer(run_id.to_s, 10)
    rescue ArgumentError
      raise Error, "workflow run ID must be numeric"
    end

    def request(path, method: nil, body: nil)
      args = ["api", path]
      args.concat(["--method", method]) if method
      args.concat(["--field", "body=#{body}"]) if body
      parse_response(execute(args))
    end

    def execute(args)
      out, err, status = Open3.capture3(
        { "GH_TOKEN" => @token }, "gh", *args
      )
      raise Error, "GitHub API failed: #{err.lines.last(8).join}" unless
        status.success?

      out
    end

    def parse_response(output)
      JSON.parse(output)
    rescue JSON::ParserError => e
      raise Error, "GitHub API returned invalid JSON: #{e.message}"
    end
  end
end
