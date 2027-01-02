# frozen_string_literal: true

require "fileutils"
require "json"

module AcceptanceKit
  # Persists command transcripts and formats command failures for diagnostics.
  module CommandLog
    module_function

    def run(path, label, args, cwd:, env: {}, progress: nil)
      result = Command.capture(
        args, cwd: cwd, env: env, progress: progress, label: label
      )
      append(path, label, args, cwd, result, progress: progress)
      unless result.status.success?
        raise failure(args, result, progress: progress)
      end

      result
    end

    def note(path, label, value)
      FileUtils.mkdir_p(File.dirname(path))
      File.open(path, "a") do |file|
        file.puts JSON.generate("step" => label, "path" => value)
      end
    end

    def append(path, label, args, cwd, result, progress: nil)
      FileUtils.mkdir_p(File.dirname(path))
      File.open(path, "a") do |file|
        file.puts JSON.generate(entry(label, args, cwd, result, progress))
        output(file, "stdout", result.stdout)
        output(file, "stderr", result.stderr)
        file.puts
      end
    end

    def entry(label, args, cwd, result, progress)
      argv = progress ? progress.redact_argv(args) : args
      { "step" => label, "argv" => argv, "cwd" => cwd,
        "exit_code" => Command.exit_code(result.status) }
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
