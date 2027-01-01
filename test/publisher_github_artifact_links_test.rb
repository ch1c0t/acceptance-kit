# frozen_string_literal: true

require_relative "test_helper"
require "minitest/mock"

# Tests GitHub Actions artifact URL resolution for RED publication.
class GitHubAPIArtifactLinksTest < Minitest::Test
  # A successful process status for the gh API stub.
  class SuccessfulStatus
    def success?
      true
    end
  end

  def test_resolves_requested_unexpired_artifacts
    api = AcceptanceKit::GitHubAPI.new(token: "token")
    output = JSON.generate("artifacts" => [
      { "id" => 12, "name" => "acceptance.red-reproduce.rb" },
      { "id" => 13, "name" => "acceptance-kit-red-proof", "expired" => true },
      { "id" => 14, "name" => "other-artifact" }
    ])
    response = nil
    Open3.stub(:capture3, lambda { |env, *args|
      assert_equal "token", env.fetch("GH_TOKEN")
      assert_equal ["gh", "api", "repos/example/suite/actions/runs/123/artifacts?per_page=100"], args
      [output, "", SuccessfulStatus.new]
    }) do
      response = api.artifact_download_urls(
        "example/suite", "123",
        ["acceptance.red-reproduce.rb", "acceptance-kit-red-proof"]
      )
    end
    assert_equal({
      "acceptance.red-reproduce.rb" =>
        "https://github.com/example/suite/actions/runs/123/artifacts/12"
    }, response)
  end

  def test_rejects_a_non_numeric_run_id
    api = AcceptanceKit::GitHubAPI.new(token: "token")
    assert_raises(AcceptanceKit::Error) do
      api.artifact_download_urls("example/suite", "../other", [])
    end
  end

  def test_cli_accepts_a_custom_bundle_artifact_name
    values = AcceptanceKit::CLI.publication_values(%w[
      --evidence evidence.json --report report.md
      --repository example/suite --pull-request 1
      --head abc123 --run-id 123 --artifact-name proof-bundle
    ])
    assert_equal "proof-bundle", values.fetch(:artifact_name)
  end
end
