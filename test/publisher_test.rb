# frozen_string_literal: true

require_relative "test_helper"
require_relative "support/publisher_fake_api"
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
    path = File.join(ROOT, "examples/red-evidence.json")
    JSON.parse(File.read(path))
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

  def prepare_reproducer
    @data["change"]["url"] =
      "https://github.com/#{@repository}/pull/12"
    @data["run"]["ruby_version"] = RUBY_VERSION
    File.write(@evidence, JSON.pretty_generate(@data))
    script = File.join(@dir, "acceptance.red-reproduce.rb")
    File.write(script, "#!/usr/bin/env ruby\nputs 'replay'\n")
    metadata = {
      "schema" => "acceptance.red.reproduction.v1",
      "suite_repository" => @repository,
      "pull_request" => 12,
      "base_revision" => @data.dig("suite", "base_revision"),
      "head_revision" => @head,
      "kit_revision" => @data.dig("run", "kit_revision"),
      "git_object_format" => "sha1",
      "kit_git_object_format" => "sha1",
      "ruby_version" => RUBY_VERSION,
      "change_id" => @data.dig("change", "id"),
      "change_url" => @data.dig("change", "url"),
      "script_sha256" => Digest::SHA256.file(script).hexdigest
    }
    File.write(
      File.join(@dir, "acceptance.red-reproduction.json"),
      JSON.pretty_generate(metadata)
    )
    script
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

  def test_publishes_when_artifacts_are_missing
    api = PublisherFakeAPI.new(@head)
    api.artifact_ids = {}
    assert_equal "PUBLISHED", publisher(api).call
    refute_includes api.items.first.fetch("body"), "### Reproduce"
  end

  def test_publishes_immutable_script_record_once_per_attempt
    script = prepare_reproducer
    api = PublisherFakeAPI.new(@head)
    assert_equal "PUBLISHED", publisher(api, reproducer: script).call
    assert_equal 2, api.created
    record = api.items.first.fetch("body")
    digest = Digest::SHA256.file(script).hexdigest
    assert_includes record, "<!-- acceptance-kit-red-proof-record:#{@head}:123:1 -->"
    assert_includes record, digest
    embedded = record.match(%r{<pre><code>(.*?)</code></pre>}m).fetch(1)
    recovered = CGI.unescapeHTML(embedded)
    assert_equal File.read(script), recovered
    assert_equal digest, Digest::SHA256.hexdigest(recovered)
    summary = api.items.last.fetch("body")
    assert_includes summary, "[Immutable proof-run record]"

    assert_equal "PUBLISHED", publisher(api, reproducer: script).call
    assert_equal 2, api.created
    assert_equal 1, api.updated
    assert_equal record, api.items.first.fetch("body")
    assert_empty api.deleted
    api.items.first["body"] << "changed"
    error = assert_raises(AcceptanceKit::Error) do
      publisher(api, reproducer: script).call
    end
    assert_equal "immutable proof-run comment differs", error.message
  end

  def test_links_the_pinned_source_release_from_both_records
    script = prepare_reproducer
    archive = File.join(@dir, "acceptance.red-source-archive.tar.gz")
    File.write(archive, "source bundle")
    digest = Digest::SHA256.file(archive).hexdigest
    File.write(
      script,
      File.read(script).sub(
        "#!/usr/bin/env ruby\n",
        "#!/usr/bin/env ruby\nSOURCE_ARCHIVE_SHA256 = \"#{digest}\"\n"
      )
    )
    metadata_path = File.join(@dir, "acceptance.red-reproduction.json")
    metadata = JSON.parse(File.read(metadata_path))
    metadata["source_archive_sha256"] = digest
    metadata["script_sha256"] = Digest::SHA256.file(script).hexdigest
    File.write(metadata_path, JSON.pretty_generate(metadata))
    url = "https://github.com/#{@repository}/releases/tag/" \
          "acceptance-red-pr-12-#{@head}-123-1"
    api = PublisherFakeAPI.new(@head)

    assert_equal "PUBLISHED",
                 publisher(api, reproducer: script,
                           source_archive_url: url).call
    assert_includes api.items.first.fetch("body"), digest
    assert_includes api.items.last.fetch("body"), url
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
