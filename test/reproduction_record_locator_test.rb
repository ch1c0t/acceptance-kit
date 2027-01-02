# frozen_string_literal: true

require_relative "test_helper"

class ReproductionRecordLocatorTest < Minitest::Test
  def test_parses_a_comment_permalink
    locator = locate("https://github.com/ch1c0t/example.acceptance/pull/12#issuecomment-1234")
    assert_equal "ch1c0t/example.acceptance", locator.repository
    assert_equal 12, locator.pull_request
    assert_equal 1234, locator.comment_id
  end

  def test_rejects_non_github_comment_urls
    error = assert_raises(AcceptanceKit::Error) do
      locate("https://example.com/ch1c0t/repo/pull/12#issuecomment-1234")
    end
    assert_includes error.message, "GitHub pull-request comment URL"
  end

  private

  def locate(url)
    AcceptanceKit::ReproductionRecordLocator.new(url).call
  end
end
