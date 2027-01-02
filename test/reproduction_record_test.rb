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
    replay = lambda do |descriptor, proof_id:|
      result = [descriptor, proof_id]
      0
    end
    assert_equal 0, record(replay: replay).call(
      execute: true, proof_id: "proof.one"
    )
    assert_equal [@fixture.descriptor, "proof.one"], result
  end

  private

  def record(replay: nil)
    fetcher = ->(_locator) { @fixture.comment }
    options = { fetcher: fetcher }
    options[:replay] = replay if replay
    url = "https://github.com/ch1c0t/example.acceptance/pull/12"
    AcceptanceKit::ReproductionRecord.new(
      "#{url}#issuecomment-1234", **options
    )
  end
end
