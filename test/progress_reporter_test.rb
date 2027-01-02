# frozen_string_literal: true

require_relative "test_helper"
require "json"
require "tmpdir"

# Tests durable progress events and safe command transcripts.
class ProgressReporterTest < Minitest::Test
  def test_writes_events_as_json_lines_and_to_the_console
    Dir.mktmpdir do |dir|
      path = File.join(dir, "progress.jsonl")
      reporter = AcceptanceKit::ProgressReporter.new(log_path: path)
      output, = capture_io do
        reporter.event("reproduction.started", "Starting replay", head: "abc")
      end
      event = JSON.parse(File.read(path))

      assert_includes output, "[acceptance-kit] Starting replay"
      assert_equal "reproduction.started", event.fetch("event")
      assert_equal "abc", event.fetch("head")
      assert_match(/Z\z/, event.fetch("timestamp"))
      assert_equal 0o600, File.stat(path).mode & 0o777
    end
  end

  def test_redacts_secret_switches_and_assignments
    Dir.mktmpdir do |dir|
      path = File.join(dir, "progress.jsonl")
      reporter = AcceptanceKit::ProgressReporter.new(log_path: path)
      output, = capture_io do
        reporter.command_started(
          label: "publish", argv: ["tool", "--token", "hidden",
                                  "API_KEY=also-hidden"], cwd: dir
        )
      end
      event = JSON.parse(File.read(path))

      assert_equal ["tool", "--token", "[REDACTED]",
                    "API_KEY=[REDACTED]"], event.fetch("argv")
      refute_includes output, "hidden"
      refute_includes File.read(path), "also-hidden"
    end
  end
end
