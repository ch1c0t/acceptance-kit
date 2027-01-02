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
      execute(request, progress)
    end

    def execute(request, progress)
      args = arguments(request)
      result = run_command(request, progress, args)
      append_log(request, args, result, progress)
      result
    end

    def run_command(request, progress, args)
      Command.capture(
        args, cwd: request.root, env: environment(request),
        progress: progress, label: command_label(request)
      )
    end

    def command_label(request)
      "acceptance tests: #{request.tests.join(", ")}"
    end

    def append_log(request, args, result, progress)
      return unless request.log_path

      record = CommandLog::Record.new(
        path: request.log_path, label: "test runner", args: args,
        cwd: request.root, result: result
      )
      CommandLog.append(record, progress: progress)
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
