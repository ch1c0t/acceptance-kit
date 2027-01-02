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

  def test_rejects_missing_comments
    http = ReproductionRecordFakeHTTP.new("{}", code: "404")
    error = assert_raises(AcceptanceKit::Error) do
      AcceptanceKit::GitHubCommentFetcher.new(http: http).call(locator)
    end
    assert_includes error.message, "HTTP 404"
  end

  private

  def locator
    AcceptanceKit::ReproductionRecordLocator::Locator.new(
      repository: "ch1c0t/example.acceptance",
      pull_request: 12, comment_id: 1234
    )
  end
end
