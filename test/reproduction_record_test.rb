# frozen_string_literal: true

require_relative "test_helper"
require_relative "support/reproduction_record_fixture"

class ReproductionRecordTest < Minitest::Test
  def setup
    @fixture = ReproductionRecordFixture.new
  end

  def test_validates_without_executing
    output, = capture_io { assert_equal 0, record.call }
    assert_includes output, "VALID RECORD"
    assert_includes output, "Not executed"
  end

  def test_requires_explicit_consent_before_replay
    result = nil
    replay = ->(descriptor, proof_id:) { result = [descriptor, proof_id]; 0 }
    AcceptanceKit::Reproducer.stub(:replay, replay) do
      assert_equal 0, record.call(execute: true, proof_id: "proof.one")
    end
    assert_equal [@fixture.descriptor, "proof.one"], result
  end

  private

  def record
    fetcher = ->(_locator) { @fixture.comment }
    AcceptanceKit::ReproductionRecord.new(
      "https://github.com/ch1c0t/example.acceptance/pull/12" \
      "#issuecomment-1234", fetcher: fetcher
    )
  end
end
