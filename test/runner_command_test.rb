# frozen_string_literal: true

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

  private

  def test_request(dir)
    artifact, report, log = command_paths(dir)
    File.write(artifact, "fixture")
    AcceptanceKit::TestCommand::Request.new(
      root: dir, config: command_config(artifact),
      tests: ["one test.rb", "two.rb"], artifact: artifact,
      report: report, log_path: log
    )
  end

  def command_paths(dir)
    %w[program report.json test.log].map { |name| File.join(dir, name) }
  end

  def command_config(artifact)
    script = "raise unless File.file?(ENV.fetch('SUBJECT')); " \
      "File.write(ARGV.shift, '{}')"
    { "command" => [RbConfig.ruby, "-e", script, "{report}", "{tests}"],
      "environment" => { "SUBJECT" => "{artifact}" } }
  end
end
