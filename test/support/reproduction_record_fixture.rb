# frozen_string_literal: true

require "cgi"
require "digest"

# Builds an authentic-looking permanent RED record for local tests.
class ReproductionRecordFixture
  attr_reader :locator, :comment, :descriptor, :script

  def initialize
    @locator = build_locator
    @descriptor = build_descriptor
    @script = AcceptanceKit::ReproductionScript.render(@descriptor)
    @comment = build_comment
  end

  def replace_script(script, update_digest: false)
    body = @comment.fetch("body")
    body = body.sub(CGI.escapeHTML(@script), CGI.escapeHTML(script))
    if update_digest
      body = body.sub(Digest::SHA256.hexdigest(@script),
                      Digest::SHA256.hexdigest(script))
    end
    @comment["body"] = body
    @script = script
  end

  def replace_summary(summary)
    body = @comment.fetch("body")
    @comment["body"] = body.sub(
      "<summary>Compact Ruby reproduction launcher</summary>",
      "<summary>#{summary}</summary>"
    )
  end

  def replace_descriptor(field, value)
    @descriptor[field] = value
    script = AcceptanceKit::ReproductionScript.render(@descriptor)
    replace_script(script, update_digest: true)
  end

  private

  def build_locator
    url = "https://github.com/ch1c0t/example.acceptance/pull/12"
    AcceptanceKit::ReproductionRecordLocator.new(
      "#{url}#issuecomment-1234"
    ).call
  end

  def build_descriptor
    descriptor_identity
      .merge(descriptor_revisions)
      .merge(descriptor_sources)
      .merge(descriptor_change)
  end

  def descriptor_identity
    {
      "schema" => "acceptance.red.replay.v1", "protocol" => 1,
      "minimum_gem_version" => "0.2.1",
      "suite_repository" => "ch1c0t/example.acceptance",
      "pull_request_number" => 12
    }
  end

  def descriptor_revisions
    {
      "base_sha" => "a" * 64, "head_sha" => "b" * 64,
      "kit_sha" => "c" * 64, "manifest_path" => ".acceptance-kit.yml",
      "git_object_format" => "sha256", "kit_git_object_format" => "sha256",
      "expected_ruby" => RUBY_VERSION
    }
  end

  def descriptor_sources
    {
      "suite_url" => "https://github.com/ch1c0t/example.acceptance.git",
      "kit_url" => "https://github.com/ch1c0t/acceptance-kit.git"
    }
  end

  def descriptor_change
    {
      "change_id" => "PR-12",
      "change_url" => "https://github.com/ch1c0t/example.acceptance/pull/12"
    }
  end

  def build_comment
    {
      "id" => 1234, "user" => { "login" => "github-actions[bot]" },
      "created_at" => "2027-01-02T12:00:00Z",
      "updated_at" => "2027-01-02T12:00:00Z",
      "html_url" => comment_url,
      "issue_url" => "https://api.github.com/repos/ch1c0t/example.acceptance/issues/12",
      "body" => body
    }
  end

  def comment_url
    "https://github.com/ch1c0t/example.acceptance/pull/12#issuecomment-1234"
  end

  def body
    (record_header + record_launcher).join("\n")
  end

  def record_header
    head = "b" * 64
    [
      "<!-- acceptance-kit-red-proof-head:#{head} -->",
      "## Immutable RED reproduction record",
      "**Suite head:** \x60#{head}\x60",
      "**Script SHA-256:** \x60#{Digest::SHA256.hexdigest(@script)}\x60",
      "<details>",
      "<summary>Compact Ruby reproduction launcher</summary>"
    ]
  end

  def record_launcher
    ["<pre>#{CGI.escapeHTML(@script)}</pre>", "</details>"]
  end
end
