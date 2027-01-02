# frozen_string_literal: true

require_relative "test_helper"

class ReproductionRecordLocatorTest < Minitest::Test
  def test_parses_a_comment_permalink
    locator = locate(
      "https://github.com/ch1c0t/example.acceptance/pull/12#issuecomment-1234"
    )
    assert_equal "ch1c0t/example.acceptance", locator.repository
    assert_equal 12, locator.pull_request
    assert_equal 1234, locator.comment_id
  end

  def test_parses_a_pull_request_and_suite_head
    head = "b" * 64
    locator = locate("https://github.com/ch1c0t/example.acceptance/pull/12",
                     head: head)
    assert_nil locator.comment_id
    assert_equal head, locator.head_sha
  end

  def test_requires_a_head_for_a_pull_request_url
    error = assert_raises(AcceptanceKit::Error) do
      locate("https://github.com/ch1c0t/example.acceptance/pull/12")
    end
    assert_includes error.message, "requires --head"
  end

  def test_rejects_a_head_with_a_comment_permalink
    error = assert_raises(AcceptanceKit::Error) do
      locate("https://github.com/ch1c0t/example.acceptance/pull/12#issuecomment-1234",
             head: "b" * 64)
    end
    assert_includes error.message, "comment URL or PR URL"
  end

  def test_rejects_non_github_comment_urls
    error = assert_raises(AcceptanceKit::Error) do
      locate("https://example.com/ch1c0t/repo/pull/12#issuecomment-1234")
    end
    assert_includes error.message, "GitHub pull-request"
  end

  private

  def locate(url, head: nil)
    AcceptanceKit::ReproductionRecordLocator.new(url, head: head).call
  end
end
