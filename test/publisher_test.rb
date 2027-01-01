# frozen_string_literal: true

require_relative "test_helper"
require_relative "support/publisher_fake_api"
require "digest"
require "fileutils"
require "tmpdir"

# Shared setup and assertions for RED publisher tests.
module PublisherTestSupport
  def setup
    @dir = Dir.mktmpdir
    @evidence = File.join(@dir, "evidence.json")
    @report = File.join(@dir, "report.md")
    prepare_evidence
    File.write(@report, "<script>alert('x')</script>")
  end

  def prepare_evidence
    @data = load_evidence
    @repository = "ch1c0t/example-service.acceptance"
    @head = @data.fetch("suite").fetch("revision")
    pin_evidence
    File.write(@evidence, JSON.pretty_generate(@data))
  end

  def load_evidence
    path = File.join(ROOT, "examples/red-evidence.json")
    JSON.parse(File.read(path))
  end

  def pin_evidence
    @data["suite"]["repository"] = @repository
    @data["change"]["repository"] = @repository
    @data["run"]["id"] = "123"
    @data["run"]["kit_revision"] = "b" * 40
    @data["run"]["ruby_version"] = RUBY_VERSION
    @data["suite"]["base_revision"] = "c" * 40
    @data["change"]["url"] =
      "https://github.com/#{@repository}/pull/12"
  end

  def teardown
    FileUtils.remove_entry(@dir)
  end

  def publisher(api)
    request = AcceptanceKit::RedPublisher::Request.new(
      api: api, repository: @repository, pull_request: 12, head: @head,
      run_id: "123", evidence: @evidence, report: @report
    )
    AcceptanceKit::RedPublisher.new(request)
  end

  def assert_first_publication(api)
    assert_equal "PUBLISHED", publisher(api).call
    assert_equal 1, api.created
    body = api.items.first.fetch("body")
    assert_includes body, "VERIFIED"
    assert_artifact_links(body)
    assert_includes body, "&lt;script&gt;"
    assert_includes body, "https://github.com/ch1c0t/example-service/commit/#{"a" * 40}"
    assert_includes body, "https://github.com/ch1c0t/acceptance-kit/commit/#{"b" * 40}"
  end

  def assert_artifact_links(body)
    assert_includes body, "[Download standalone Ruby reproducer]"
    assert_includes body, "[Download complete evidence bundle (ZIP)]"
    assert_includes body, "artifacts/42"
    assert_includes body, "artifacts/41"
  end

  def assert_second_publication(api)
    assert_equal "PUBLISHED", publisher(api).call
    assert_equal 1, api.created
    assert_equal 1, api.updated
  end

  def add_duplicate_comments(api)
    api.items.concat([legacy_comment(4), legacy_comment(5)])
    api.items << {
      "id" => 6, "body" => "Other bot message",
      "user" => { "login" => "github-actions[bot]" }
    }
  end

  def legacy_comment(id)
    body = [
      "The CI run did not publish a proof report.",
      "## Interpretation", "## Phase status",
      "- RED proof: NOT REQUIRED.", "- Tested commit: abc1234",
      "## Evidence links"
    ].join("\n")
    { "id" => id, "body" => body,
      "user" => { "login" => "github-actions[bot]" } }
  end
end

# Tests publication and reconciliation of RED proof comments.
class PublisherTest < Minitest::Test
  include PublisherTestSupport

  def test_publishes_and_updates_one_bot_comment
    api = PublisherFakeAPI.new(@head)
    assert_first_publication(api)
    assert_second_publication(api)
  end

  def test_publishes_an_immutable_per_head_reproducer_comment
    script = "#!/usr/bin/env ruby\\nputs \"reproduce\"\\n"
    script_path = File.join(@dir, "acceptance.red-reproduce.rb")
    File.write(script_path, script)
    metadata = {
      "schema" => "acceptance.red.reproduction.v1",
      "suite_repository" => @repository,
      "pull_request" => 12,
      "base_revision" => "c" * 40,
      "head_revision" => @head,
      "kit_revision" => "b" * 40,
      "git_object_format" => "sha1",
      "kit_git_object_format" => "sha1",
      "ruby_version" => RUBY_VERSION,
      "change_id" => @data.dig("change", "id"),
      "change_url" => @data.dig("change", "url"),
      "script_sha256" => Digest::SHA256.hexdigest(script)
    }
    File.write(
      File.join(@dir, "acceptance.red-reproduction.json"),
      JSON.pretty_generate(metadata)
    )
    api = PublisherFakeAPI.new(@head)

    assert_equal "PUBLISHED", publisher(api).call
    assert_equal 2, api.created
    archive = api.items.find do |item|
      item.fetch("body").include?("Immutable RED reproduction record")
    end
    refute_nil archive
    assert_includes archive.fetch("body"), Digest::SHA256.hexdigest(script)
    assert_includes archive.fetch("body"), "puts &quot;reproduce&quot;"
    summary = api.items.find do |item|
      item.fetch("body").include?("Acceptance test RED proof")
    end
    assert_includes summary.fetch("body"), "Permanent per-head"
    assert_includes summary.fetch("body"), @head
  end

  def test_publishes_when_artifacts_are_missing
    api = PublisherFakeAPI.new(@head)
    api.artifact_ids = {}
    assert_equal "PUBLISHED", publisher(api).call
    refute_includes api.items.first.fetch("body"), "### Reproduce"
  end

  def test_adopts_a_legacy_unmarked_red_proof_comment
    api = PublisherFakeAPI.new(@head)
    api.items << legacy_comment(4)
    assert_equal "PUBLISHED", publisher(api).call
    assert_equal 0, api.created
    assert_equal 1, api.updated
    assert_includes api.items.first.fetch("body"),
                    AcceptanceKit::RedPublisher::MARKER
  end

  def test_collapses_duplicate_legacy_red_proof_comments
    api = PublisherFakeAPI.new(@head)
    add_duplicate_comments(api)
    assert_equal "PUBLISHED", publisher(api).call
    assert_equal [5], api.deleted
    ids = api.items.map { |item| item["id"] }
    assert_equal [4, 6], ids
    assert_equal 1, api.updated
  end

  def test_does_not_adopt_an_unrelated_bot_comment
    api = PublisherFakeAPI.new(@head)
    api.items << legacy_comment(5).merge(
      "body" => "## Interpretation\n## Phase status"
    )
    assert_equal "PUBLISHED", publisher(api).call
    assert_equal 1, api.created
    assert_equal 0, api.updated
    assert_empty api.deleted
  end

  def test_does_not_overwrite_a_user_comment_with_the_marker
    api = PublisherFakeAPI.new(@head)
    api.items << {
      "id" => 5, "body" => "<!-- acceptance-kit-red-proof --> user text",
      "user" => { "login" => "contributor" }
    }
    assert_equal "PUBLISHED", publisher(api).call
    assert_equal 1, api.created
    assert_equal 0, api.updated
  end

  def test_skips_stale_pull_request_heads
    api = PublisherFakeAPI.new("f" * 40)
    assert_equal "SKIPPED: stale PR head", publisher(api).call
    assert_equal 0, api.created
  end

  def test_rejects_evidence_for_another_run
    @data["run"]["id"] = "other"
    File.write(@evidence, JSON.pretty_generate(@data))
    assert_raises(AcceptanceKit::Error) do
      publisher(PublisherFakeAPI.new(@head)).call
    end
  end

  def test_skips_when_evidence_is_missing
    File.delete(@evidence)
    assert_equal "SKIPPED: evidence missing",
                 publisher(PublisherFakeAPI.new(@head)).call
  end
end
