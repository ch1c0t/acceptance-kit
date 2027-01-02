# frozen_string_literal: true

require "fileutils"
require "json"
require "time"

module AcceptanceKit
  # Writes durable progress events and concise human-readable updates.
  class ProgressReporter
    ENVIRONMENT_KEY = "ACCEPTANCE_KIT_PROGRESS_LOG"
    SECRET_SWITCH = /
      \A--?
      (?:access[-_]?token|auth[-_]?token|token|password|secret|
         client[-_]?secret|private[-_]?key|api[-_]?key|authorization)
      \z
    /ix
    SECRET_ASSIGNMENT = /
      (?:access[-_]?token|auth[-_]?token|token|password|secret|
         client[-_]?secret|private[-_]?key|api[-_]?key|authorization)=
    /ix

    def self.from_env(env = ENV)
      path = env[ENVIRONMENT_KEY]
      new(log_path: path) if path && !path.empty?
    end

    def initialize(log_path:, io: $stderr)
      @log_path = File.expand_path(log_path)
      @io = io
    end

    def event(name, message, **fields)
      entry = {
        "timestamp" => Time.now.utc.iso8601(6),
        "event" => name,
        "message" => message
      }.merge(fields.transform_keys(&:to_s))
      write(entry)
      @io.puts("[acceptance-kit] #{message}")
      entry
    end

    def command_started(label:, argv:, cwd:)
      safe = redact_argv(argv)
      event(
        "command.started", "Running #{label}: #{safe.join(" ")}",
        label: label, argv: safe, cwd: File.expand_path(cwd)
      )
    end

    def command_finished(label:, exit_code:, duration_ms:)
      message = "#{label} finished (exit #{exit_code}, #{duration_ms} ms)"
      event(
        "command.finished", message, label: label,
        exit_code: exit_code, duration_ms: duration_ms
      )
    end

    def redact_argv(argv)
      redact_arguments(argv.map(&:to_s))
    end

    private

    def redact_arguments(arguments)
      hidden = false
      arguments.map do |argument|
        value = redact_argument(argument, hidden)
        hidden = !hidden && SECRET_SWITCH.match?(argument)
        value
      end
    end

    def redact_argument(argument, hidden)
      return "[REDACTED]" if hidden
      return assignment_value(argument) if SECRET_ASSIGNMENT.match?(argument)

      argument
    end

    def assignment_value(argument)
      "#{argument.split("=", 2).first}=[REDACTED]"
    end

    def write(entry)
      FileUtils.mkdir_p(File.dirname(@log_path))
      File.open(
        @log_path, File::WRONLY | File::CREAT | File::APPEND, 0o600
      ) { |file| file.puts(JSON.generate(entry)) }
      File.chmod(0o600, @log_path)
    end
  end
end
