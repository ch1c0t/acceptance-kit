# frozen_string_literal: true

require_relative "test_helper"
require "fileutils"
require "tmpdir"

# Tests publication and reconciliation of RED proof comments.
class PublisherTest < Minitest::Test
  # A recording GitHub API double for publisher behavior tests.
  class FakeAPI
    attr_reader :created, :updated, :deleted, :items

    def initialize(head)
      @head = head
      @items = []
      @created = 0
      @updated = 0
      @deleted = []
    end

    def pull_request_head(_repository, _number)
      @head
    end

    def comments(_repository, _number)
      @items
    end

    def create_comment(_repository, _number, body)
      @created += 1
      @items << { "id" => 7, "body" => body,
                  "user" => { "login" => "github-actions[bot]" } }
    end

    def update_comment(_repository, id, body)
      @updated += 1
      @items.find { |item| item["id"] == id }["body"] = body
    end

    def delete_comment(_repository, id)
      @deleted << id
      @items.reject! { |item| item["id"] == id }
    end
  end

  def setup
    @dir = Dir.mktmpdir
    @evidence = File.join(@dir, "evidence.json")
    @report = File.join(@dir, "report.md")
    @data = JSON.parse(File.read(File.join(ROOT,
                                           "examples/red-evidence.json")))
    @repository = "ch1c0t/example-service.acceptance"
    @head = @data.fetch("suite").fetch("revision")
    @data["suite"]["repository"] = @repository
    @data["change"]["repository"] = @repository
    @data["run"]["id"] = "123"
    @data["run"]["kit_revision"] = "b" * 40
    File.write(@evidence, JSON.pretty_generate(@data))
    File.write(@report, "<script>alert('x')</script>")
  end

  def teardown
    FileUtils.remove_entry(@dir)
  end

  def publisher(api)
    AcceptanceKit::RedPublisher.new(api: api,
                                    repository: @repository, pull_request: 12, head: @head,
                                    run_id: "123", evidence: @evidence, report: @report)
  end

  def test_publishes_and_updates_one_bot_comment
    api = FakeAPI.new(@head)
    assert_equal "PUBLISHED", publisher(api).call
    assert_equal 1, api.created
    assert_includes api.items[0]["body"], "VERIFIED"
    assert_includes api.items[0]["body"], "&lt;script&gt;"
    assert_includes api.items[0]["body"],
                    "https://github.com/ch1c0t/example-service/commit/#{"a" * 40}"
    assert_includes api.items[0]["body"],
                    "https://github.com/ch1c0t/acceptance-kit/commit/#{"b" * 40}"
    assert_equal "PUBLISHED", publisher(api).call
    assert_equal 1, api.created
    assert_equal 1, api.updated
  end

  def test_adopts_a_legacy_unmarked_red_proof_comment
    api = FakeAPI.new(@head)
    api.items << legacy_comment(4)
    assert_equal "PUBLISHED", publisher(api).call
    assert_equal 0, api.created
    assert_equal 1, api.updated
    assert_includes api.items[0]["body"],
                    AcceptanceKit::RedPublisher::MARKER
  end

  def test_collapses_duplicate_legacy_red_proof_comments
    api = FakeAPI.new(@head)
    api.items.concat([legacy_comment(4), legacy_comment(5)])
    api.items << { "id" => 6, "body" => "Other bot message",
                   "user" => { "login" => "github-actions[bot]" } }
    assert_equal "PUBLISHED", publisher(api).call
    assert_equal [5], api.deleted
    assert_equal([4, 6], api.items.map { |item| item["id"] })
    assert_equal 1, api.updated
  end

  def test_does_not_adopt_an_unrelated_bot_comment
    api = FakeAPI.new(@head)
    api.items << { "id" => 5, "body" =>
      "## Interpretation\n## Phase status",
                   "user" => { "login" => "github-actions[bot]" } }
    assert_equal "PUBLISHED", publisher(api).call
    assert_equal 1, api.created
    assert_equal 0, api.updated
    assert_empty api.deleted
  end

  def test_does_not_overwrite_a_user_comment_with_the_marker
    api = FakeAPI.new(@head)
    api.items << { "id" => 5, "body" =>
      "<!-- acceptance-kit-red-proof --> user text",
                   "user" => { "login" => "contributor" } }
    assert_equal "PUBLISHED", publisher(api).call
    assert_equal 1, api.created
    assert_equal 0, api.updated
  end

  def test_skips_stale_pull_request_heads
    api = FakeAPI.new("f" * 40)
    assert_equal "SKIPPED: stale PR head", publisher(api).call
    assert_equal 0, api.created
  end

  def test_rejects_evidence_for_another_run
    @data["run"]["id"] = "other"
    File.write(@evidence, JSON.pretty_generate(@data))
    assert_raises(AcceptanceKit::Error) do
      publisher(FakeAPI.new(@head)).call
    end
  end

  def test_skips_when_evidence_is_missing
    File.delete(@evidence)
    assert_equal "SKIPPED: evidence missing",
                 publisher(FakeAPI.new(@head)).call
  end

  private

  def legacy_comment(id)
    body = [
      "The CI run did not publish a proof report.",
      "## Interpretation",
      "## Phase status",
      "- RED proof: NOT REQUIRED.",
      "- Tested commit: abc1234",
      "## Evidence links"
    ].join("\n")
    { "id" => id, "body" => body,
      "user" => { "login" => "github-actions[bot]" } }
  end
end
