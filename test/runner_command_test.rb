require "rbconfig"
require "tmpdir"

class RunnerCommandTest < Minitest::Test
  def test_expands_tests_as_separate_arguments
    args = AcceptanceKit::TestCommand.expand(
      "{tests}", ["file one.rb", "two.rb"], "/bin/app", "/tmp/r.json"
    )
    assert_equal ["file one.rb", "two.rb"], args
  end

  def test_runs_configured_argv_and_environment
    Dir.mktmpdir do |dir|
      artifact = File.join(dir, "program")
      report = File.join(dir, "report.json")
      File.write(artifact, "fixture")
      script = "raise unless File.file?(ENV.fetch('SUBJECT')); " \
        "File.write(ARGV.shift, '{}')"
      config = {
        "command" => [RbConfig.ruby, "-e", script, "{report}", "{tests}"],
        "environment" => {"SUBJECT" => "{artifact}"}
      }
      result = AcceptanceKit::TestCommand.call(
        dir, config, ["one test.rb", "two.rb"], artifact, report
      )
      assert result.status.success?
      assert File.file?(report)
    end
  end
end
