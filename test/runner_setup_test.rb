# frozen_string_literal: true

require_relative "test_helper"
require "tmpdir"

# Tests execution and failure reporting for configured setup commands.
class RunnerSetupTest < Minitest::Test
  def test_runs_setup_commands_in_suite_root
    Dir.mktmpdir do |root|
      path = File.join(root, "prepared")
      command = ["ruby", "-e", "File.write(ARGV.fetch(0), 'ready')", path]
      runner = AcceptanceKit::Runner.new(nil)
      runner.prepare(root, [command])
      assert_equal "ready", File.read(path)
      log = File.join(root, "build", "acceptance-proof-work",
                      "logs", "setup.log")
      assert_includes File.read(log), "setup 1"
    end
  end
end
