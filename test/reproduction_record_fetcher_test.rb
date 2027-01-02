# frozen_string_literal: true

require_relative "test_helper"
require_relative "support/reproduction_record_fake_http"

class ReproductionRecordFetcherTest < Minitest::Test
  def test_fetches_the_exact_comment_from_the_github_api
    http = ReproductionRecordFakeHTTP.new('{"id":1234}')
    comment = AcceptanceKit::GitHubCommentFetcher.new(http: http).call(locator)
    assert_equal 1234, comment.fetch("id")
    assert_equal "/repos/ch1c0t/example.acceptance/issues/comments/1234",
                 http.last_request.path
    assert_equal "application/vnd.github+json", http.last_request["Accept"]
  end

  def test_finds_a_record_by_pull_request_and_suite_head
    head = "b" * 64
    http = ReproductionRecordFakeHTTP.new(JSON.generate([record(head)]))
    comment = AcceptanceKit::GitHubCommentFetcher.new(http: http).call(
      locator(head: head)
    )
    assert_equal 1234, comment.fetch("id")
    assert_equal(
      "/repos/ch1c0t/example.acceptance/issues/12/comments?per_page=100&page=1",
      http.last_request.path
    )
  end

  def test_rejects_a_missing_permanent_record
    http = ReproductionRecordFakeHTTP.new("[]")
    error = assert_raises(AcceptanceKit::Error) do
      AcceptanceKit::GitHubCommentFetcher.new(http: http).call(
        locator(head: "b" * 64)
      )
    end
    assert_includes error.message, "no permanent record"
  end

  def test_rejects_duplicate_permanent_records
    head = "b" * 64
    http = ReproductionRecordFakeHTTP.new(
      JSON.generate([record(head), record(head).merge("id" => 1235)])
    )
    error = assert_raises(AcceptanceKit::Error) do
      AcceptanceKit::GitHubCommentFetcher.new(http: http).call(
        locator(head: head)
      )
    end
    assert_includes error.message, "multiple permanent records"
  end

  def test_rejects_missing_comments
    http = ReproductionRecordFakeHTTP.new("{}", code: "404")
    error = assert_raises(AcceptanceKit::Error) do
      AcceptanceKit::GitHubCommentFetcher.new(http: http).call(locator)
    end
    assert_includes error.message, "HTTP 404"
  end

  private

  def locator(head: nil)
    AcceptanceKit::ReproductionRecordLocator::Locator.new(
      repository: "ch1c0t/example.acceptance",
      pull_request: 12, comment_id: head ? nil : 1234, head_sha: head
    )
  end

  def record(head)
    {
      "id" => 1234,
      "body" => "<!-- acceptance-kit-red-proof-head:#{head} -->\n" \
                "## Immutable RED reproduction record",
      "user" => { "login" => "github-actions[bot]" }
    }
  end
end
