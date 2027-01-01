# frozen_string_literal: true

require_relative "../test_helper"
require_relative "publisher_fake_api"
require_relative "publisher_reproducer_fixture"
require "cgi"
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
    JSON.parse(File.read(File.join(ROOT, "examples/red-evidence.json")))
  end

  def pin_evidence
    @data["suite"]["repository"] = @repository
    @data["change"]["repository"] = @repository
    @data["run"]["id"] = "123"
    @data["run"]["kit_revision"] = "b" * 40
  end

  def teardown
    FileUtils.remove_entry(@dir)
  end

  def publisher(api, reproducer: nil, source_archive_url: nil)
    request = AcceptanceKit::RedPublisher::Request.new(
      api: api, repository: @repository, pull_request: 12, head: @head,
      run_id: "123", evidence: @evidence, report: @report,
      reproducer: reproducer, source_archive_url: source_archive_url
    )
    AcceptanceKit::RedPublisher.new(request)
  end

  def prepare_reproducer
    script = PublisherReproducerFixture.new(
      @dir, @data, @repository, @head
    ).write
    File.write(@evidence, JSON.pretty_generate(@data))
    script
  end

  def assert_first_publication(api)
    assert_equal "PUBLISHED", publisher(api).call
    assert_equal 1, api.created
    body = api.items.first.fetch("body")
    assert_includes body, "VERIFIED"
    assert_artifact_links(body)
    assert_includes body, "&lt;script&gt;"
    assert_includes body,
                    "https://github.com/ch1c0t/example-service/commit/#{"a" * 40}"
    assert_includes body,
                    "https://github.com/ch1c0t/acceptance-kit/commit/#{"b" * 40}"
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
