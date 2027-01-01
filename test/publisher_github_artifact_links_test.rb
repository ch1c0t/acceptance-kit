# frozen_string_literal: true

require_relative "test_helper"
require "tmpdir"

# Tests GitHub Actions artifact URL resolution for RED publication.
class GitHubAPIArtifactLinksTest < Minitest::Test
  def test_resolves_requested_unexpired_artifacts
    assert_equal expected_urls, artifact_urls
  end

  def test_rejects_a_non_numeric_run_id
    api = AcceptanceKit::GitHubAPI.new(token: "token")
    assert_raises(AcceptanceKit::Error) do
      api.artifact_download_urls("example/suite", "../other", [])
    end
  end

  def test_cli_accepts_a_custom_bundle_artifact_name
    values = AcceptanceKit::CLI.publication_values(cli_arguments)
    assert_equal "proof-bundle", values.fetch(:artifact_name)
  end

  private

  def artifact_urls
    api = AcceptanceKit::GitHubAPI.new(token: "token")
    with_fake_gh do
      api.artifact_download_urls("example/suite", "123", artifact_names)
    end
  end

  def expected_urls
    {
      "acceptance.red-reproduce.rb" =>
        "https://github.com/example/suite/actions/runs/123/artifacts/12"
    }
  end

  def artifact_names
    ["acceptance.red-reproduce.rb", "acceptance-kit-red-proof"]
  end

  def cli_arguments
    %w[--evidence evidence.json --report report.md
       --repository example/suite --pull-request 1
       --head abc123 --run-id 123 --artifact-name proof-bundle]
  end

  def with_fake_gh(&block)
    Dir.mktmpdir do |directory|
      prepare_fake_gh(directory)
      with_path(directory, &block)
    end
  end

  def prepare_fake_gh(directory)
    executable = File.join(directory, "gh")
    File.write(executable, fake_gh_script)
    File.chmod(0o755, executable)
  end

  def with_path(directory, &block)
    old_path = ENV.fetch("PATH")
    ENV["PATH"] = "#{directory}:#{old_path}"
    block.call
  ensure
    ENV["PATH"] = old_path
  end

  def fake_gh_script
    output = JSON.generate("artifacts" => artifact_records)
    args = ["api", "repos/example/suite/actions/runs/123/artifacts?per_page=100"]
    <<~RUBY
      #!/usr/bin/env ruby
      abort "token missing" unless ENV["GH_TOKEN"] == "token"
      abort "unexpected arguments" unless ARGV == #{args.inspect}
      puts #{output.inspect}
    RUBY
  end

  def artifact_records
    [
      { "id" => 12, "name" => "acceptance.red-reproduce.rb" },
      { "id" => 13, "name" => "acceptance-kit-red-proof", "expired" => true },
      { "id" => 14, "name" => "other-artifact" }
    ]
  end
end
