# frozen_string_literal: true

require_relative "test_helper"
require "open3"

# Tests reproducibility scripts pin the expected inputs and reject head drift.
class RunnerReproducerTest < Minitest::Test
  def test_pins_reproduction_inputs_and_rejects_head_drift
    script = reproduction_script
    assert_revision_pins(script)
    assert_head_guard(script)
    assert_valid_shell(script)
  end

  private

  def reproduction_script
    input = AcceptanceKit::Reproducer::Inputs.new(
      suite: "ch1c0t/example.acceptance", number: 24,
      base: "b" * 64, head: "c" * 64, kit: "a" * 64,
      manifest: ".acceptance-kit.yml", format: "sha256"
    )
    AcceptanceKit::Reproducer.render(input)
  end

  def assert_revision_pins(script)
    assert_includes script, "refs/pull/$PULL_REQUEST_NUMBER/head"
    assert_includes script, "EXPECTED_RUBY=#{RUBY_VERSION}"
    assert_includes script, "KIT_SHA=#{"a" * 64}"
    assert_includes script, "KIT_GIT_OBJECT_FORMAT=sha256"
    assert_includes script, "GIT_OBJECT_FORMAT=sha256"
  end

  def assert_head_guard(script)
    assert_includes script, "PR head changed"
    assert_includes script, 'checkout --detach "$HEAD_SHA"'
    assert_includes script, "tee \"$WORK_DIR/reproduction.log\""
  end

  def assert_valid_shell(script)
    _, error, status = Open3.capture3("bash", "-n", stdin_data: script)
    assert status.success?, error
  end
end
