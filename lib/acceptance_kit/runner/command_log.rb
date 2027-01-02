# frozen_string_literal: true

require "fileutils"
require "json"

module AcceptanceKit
  # Persists command transcripts and formats command failures for diagnostics.
  module CommandLog
    module_function

    Record = Struct.new(
      :path, :label, :args, :cwd, :result, keyword_init: true
    )

    def run(path, label, args, cwd:, progress: nil)
      result = Command.capture(
        args, cwd: cwd, progress: progress, label: label
      )
      record = Record.new(
        path: path, label: label, args: args, cwd: cwd, result: result
      )
      append(record, progress: progress)
      raise failure(args, result, progress: progress) unless
        result.status.success?

      result
    end

    def note(path, label, value)
      FileUtils.mkdir_p(File.dirname(path))
      File.open(path, "a") do |file|
        file.puts JSON.generate("step" => label, "path" => value)
      end
    end

    def append(record, progress: nil)
      FileUtils.mkdir_p(File.dirname(record.path))
      File.open(record.path, "a") do |file|
        file.puts JSON.generate(entry(record, progress))
        output(file, "stdout", record.result.stdout)
        output(file, "stderr", record.result.stderr)
        file.puts
      end
    end

    def entry(record, progress)
      argv = progress ? progress.redact_argv(record.args) : record.args
      { "step" => record.label, "argv" => argv, "cwd" => record.cwd,
        "exit_code" => Command.exit_code(record.result.status) }
    end

    def output(file, stream, value)
      file.puts "[#{stream}]"
      file.write(value)
      file.puts unless value.end_with?("\n")
    end

    def failure(args, result, progress: nil)
      argv = progress ? progress.redact_argv(args) : args
      tail = (result.stdout + result.stderr).lines.last(12).join
      Error.new("command failed: #{argv.join(" ")}\n#{tail}")
    end
  end
end
