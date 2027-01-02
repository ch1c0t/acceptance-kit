# frozen_string_literal: true

require_relative "test_helper"
require "rbconfig"
require "tmpdir"

# Tests configured test command expansion and execution.
class RunnerCommandTest < Minitest::Test
  def test_expands_tests_as_separate_arguments
    args = AcceptanceKit::TestCommand.expand(
      "{tests}", ["file one.rb", "two.rb"], "/bin/app", "/tmp/r.json"
    )
    assert_equal ["file one.rb", "two.rb"], args
  end

  def test_runs_configured_argv_and_environment
    Dir.mktmpdir do |dir|
      request = test_request(dir)
      result = AcceptanceKit::TestCommand.call(request)
      assert result.status.success?
      assert File.file?(request.report)
      assert_includes File.read(request.log_path), "test runner"
    end
  end

  def test_streams_output_and_records_command_metadata
    Dir.mktmpdir do |dir|
      path = File.join(dir, "progress.jsonl")
      reporter = AcceptanceKit::ProgressReporter.new(log_path: path)
      output, error = capture_io do
        result = AcceptanceKit::Command.capture(
          [RbConfig.ruby, "-e", "puts 'stdout'; warn 'stderr'"],
          cwd: dir, progress: reporter, label: "fixture build"
        )
        assert result.status.success?
      end
      events = File.readlines(path).map { |line| JSON.parse(line) }

      assert_includes output, "stdout"
      assert_includes error, "stderr"
      assert_equal %w[command.started command.finished],
                   events.map { |event| event.fetch("event") }
      assert_equal 0, events.last.fetch("exit_code")
      assert_operator events.last.fetch("duration_ms"), :>=, 0
      assert_equal File.expand_path(dir), events.first.fetch("cwd")
    end
  end

  def test_redacts_command_arguments_in_persisted_logs
    Dir.mktmpdir do |dir|
      path = File.join(dir, "command.log")
      progress = AcceptanceKit::ProgressReporter.new(
        log_path: File.join(dir, "progress.jsonl")
      )
      status = Struct.new(:success?, :exitstatus, :termsig).new(true, 0, nil)
      result = AcceptanceKit::Command::Result.new("", "", status)
      AcceptanceKit::CommandLog.append(
        path, "secret command", ["tool", "--token", "hidden", "API_KEY=also-hidden"],
        dir, result, progress: progress
      )
      contents = File.read(path)

      refute_includes contents, "hidden"
      refute_includes contents, "also-hidden"
      assert_includes contents, "[REDACTED]"
    end
  end

  private

  def test_request(dir)
    artifact, report, log = command_paths(dir)
    File.write(artifact, "fixture")
    AcceptanceKit::TestCommand::Request.new(
      root: dir, config: command_config,
      tests: ["one test.rb", "two.rb"], artifact: artifact,
      report: report, log_path: log
    )
  end

  def command_paths(dir)
    %w[program report.json test.log].map { |name| File.join(dir, name) }
  end

  def command_config
    script = "raise unless File.file?(ENV.fetch('SUBJECT')); " \
      "File.write(ARGV.shift, '{}')"
    { "command" => [RbConfig.ruby, "-e", script, "{report}", "{tests}"],
      "environment" => { "SUBJECT" => "{artifact}" } }
  end
end
