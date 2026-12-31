# frozen_string_literal: true

require "fileutils"
require_relative "command_log"

module AcceptanceKit
  # Expands and runs the configured test command for a proof.
  module TestCommand
    module_function

    def call(root, config, tests, artifact, report, log_path: nil)
      FileUtils.mkdir_p(File.dirname(report))
      FileUtils.rm_f(report)
      args = config.fetch("command").flat_map do |arg|
        expand(arg, tests, artifact, report)
      end
      env = config.fetch("environment", {}).transform_values do |value|
        value.gsub("{artifact}", artifact).gsub("{report}", report)
      end
      result = Command.capture(args, cwd: root, env: env)
      CommandLog.append(log_path, "test runner", args, root, result) if log_path
      result
    end

    def expand(arg, tests, artifact, report)
      return tests if arg == "{tests}"

      [arg.gsub("{artifact}", artifact).gsub("{report}", report)]
    end
  end
end
