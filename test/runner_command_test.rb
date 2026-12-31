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
      result, report, log = run_test_command(dir)
      assert result.status.success?
      assert File.file?(report)
      assert_includes File.read(log), "test runner"
    end
  end

  private

  def run_test_command(dir)
    artifact = File.join(dir, "program")
    report = File.join(dir, "report.json")
    log = File.join(dir, "test.log")
    File.write(artifact, "fixture")
    script = "raise unless File.file?(ENV.fetch('SUBJECT')); " \
      "File.write(ARGV.shift, '{}')"
    config = {
      "command" => [RbConfig.ruby, "-e", script, "{report}", "{tests}"],
      "environment" => { "SUBJECT" => "{artifact}" }
    }
    request = AcceptanceKit::TestCommand::Request.new(
      root: dir, config: config, tests: ["one test.rb", "two.rb"],
      artifact: artifact, report: report, log_path: log
    )
    [AcceptanceKit::TestCommand.call(request), report, log]
  end
end
