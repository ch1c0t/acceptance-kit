# frozen_string_literal: true

require_relative "test_helper"
require_relative "support/reproduction_record_fixture"

class ReproductionRecordValidationTest < Minitest::Test
  def setup
    @fixture = ReproductionRecordFixture.new
  end

  def test_accepts_legacy_launcher_summary
    @fixture.replace_summary("Standalone Ruby reproducer")
    assert_equal @fixture.descriptor, validate_record
  end

  def test_rejects_a_comment_not_authored_by_actions
    @fixture.comment["user"]["login"] = "maintainer"
    assert_invalid("not published by GitHub Actions")
  end

  def test_rejects_an_edited_comment
    @fixture.comment["updated_at"] = "2027-01-02T12:01:00Z"
    assert_invalid("has been edited")
  end

  def test_rejects_a_tampered_launcher
    @fixture.replace_script("# changed")
    assert_invalid("digest differs")
  end

  def test_rejects_a_launcher_with_a_recomputed_digest
    script = @fixture.script.sub(
      "#!/usr/bin/env ruby", "#!/usr/bin/env ruby\n# changed"
    )
    @fixture.replace_script(script, update_digest: true)
    assert_invalid("launcher is not canonical")
  end

  def test_rejects_a_mismatched_per_head_marker
    @fixture.comment["body"].sub!("b" * 64, "d" * 64)
    assert_invalid("invalid immutable RED")
  end

  def test_rejects_a_descriptor_for_another_pull_request
    @fixture.replace_descriptor("pull_request_number", 13)
    assert_invalid("identity differs")
  end

  def test_rejects_a_noncanonical_suite_source
    @fixture.replace_descriptor("suite_url", "https://evil.example/suite.git")
    assert_invalid("suite URL is not canonical")
  end

  def test_rejects_a_different_ruby_runtime
    @fixture.replace_descriptor("expected_ruby", "0.0.0")
    assert_invalid("expected Ruby")
  end

  private

  def assert_invalid(message)
    error = assert_raises(AcceptanceKit::Error) { validate_record }
    assert_includes error.message, message
  end

  def validate_record
    AcceptanceKit::ReproductionRecordValidator.new(
      @fixture.locator, @fixture.comment
    ).call
  end
end
