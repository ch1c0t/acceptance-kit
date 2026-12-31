# frozen_string_literal: true

require_relative "test_helper"
require "open3"

# Tests reproducibility scripts pin the expected inputs and reject head drift.
class RunnerReproducerTest < Minitest::Test
  def test_pins_reproduction_inputs_and_rejects_head_drift
    kit = "a" * 64
    base = "b" * 64
    head = "c" * 64
    script = AcceptanceKit::Reproducer.render(
      "ch1c0t/example.acceptance", 24, base, head, kit,
      ".acceptance-kit.yml", "sha256"
    )
    assert_includes script, "refs/pull/$PULL_REQUEST_NUMBER/head"
    assert_includes script, "EXPECTED_RUBY=#{RUBY_VERSION}"
    assert_includes script, "KIT_SHA=#{kit}"
    assert_includes script, "KIT_GIT_OBJECT_FORMAT=sha256"
    assert_includes script, "GIT_OBJECT_FORMAT=sha256"
    assert_includes script, "PR head changed"
    assert_includes script, 'checkout --detach "$HEAD_SHA"'
    assert_includes script, "tee \"$WORK_DIR/reproduction.log\""
    _, error, status = Open3.capture3("bash", "-n", stdin_data: script)
    assert status.success?, error
  end
end
