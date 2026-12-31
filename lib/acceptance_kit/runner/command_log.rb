# frozen_string_literal: true

require "fileutils"
require "json"

module AcceptanceKit
  # Persists command transcripts and formats command failures for proof diagnostics.
  module CommandLog
    module_function

    def run(path, label, args, cwd:, env: {})
      result = Command.capture(args, cwd: cwd, env: env)
      append(path, label, args, cwd, result)
      raise failure(args, result) unless result.status.success?

      result
    end

    def append(path, label, args, cwd, result)
      FileUtils.mkdir_p(File.dirname(path))
      File.open(path, "a") do |file|
        file.puts JSON.generate({
                                  "step" => label, "argv" => args, "cwd" => cwd,
                                  "exit_code" => Command.exit_code(result.status)
                                })
        file.puts "[stdout]"
        file.write(result.stdout)
        file.puts unless result.stdout.end_with?("\n")
        file.puts "[stderr]"
        file.write(result.stderr)
        file.puts unless result.stderr.end_with?("\n")
        file.puts
      end
    end

    def failure(args, result)
      tail = (result.stdout + result.stderr).lines.last(12).join
      Error.new("command failed: #{args.join(" ")}\n#{tail}")
    end
  end
end
