# frozen_string_literal: true

require "fileutils"
require_relative "command_log"

module AcceptanceKit
  # Expands and runs the configured test command for a proof.
  module TestCommand
    module_function

    Request = Struct.new(
      :root, :config, :tests, :artifact, :report, :log_path,
      keyword_init: true
    )

    def call(request, progress: nil)
      prepare_report(request.report)
      args = arguments(request)
      env = environment(request)
      label = "acceptance tests: #{request.tests.join(", ")}"
      result = Command.capture(
        args, cwd: request.root, env: env,
        progress: progress, label: label
      )
      if request.log_path
        CommandLog.append(
          request.log_path, "test runner", args, request.root,
          result, progress: progress
        )
      end
      result
    end

    def prepare_report(report)
      FileUtils.mkdir_p(File.dirname(report))
      FileUtils.rm_f(report)
    end

    def arguments(request)
      request.config.fetch("command").flat_map do |arg|
        expand(arg, request.tests, request.artifact, request.report)
      end
    end

    def environment(request)
      request.config.fetch("environment", {}).transform_values do |value|
        value.gsub("{artifact}", request.artifact).gsub("{report}", request.report)
      end
    end

    def expand(arg, tests, artifact, report)
      return tests if arg == "{tests}"

      [arg.gsub("{artifact}", artifact).gsub("{report}", report)]
    end
  end
end
