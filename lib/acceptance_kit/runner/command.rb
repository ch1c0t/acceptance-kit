# frozen_string_literal: true

require "open3"

module AcceptanceKit
  # Runs external commands and captures their output and exit status.
  module Command
    Result = Struct.new(:stdout, :stderr, :status)

    def self.capture(args, cwd:, env: {}, progress: nil, label: "command")
      return capture_quietly(args, cwd, env) unless progress

      capture_with_progress(args, cwd, env, progress, label)
    end

    def self.capture_quietly(args, cwd, env)
      out, err, status = Open3.capture3(env, *args, chdir: cwd)
      Result.new(out, err, status)
    end

    def self.capture_with_progress(args, cwd, env, progress, label)
      started = monotonic_time
      progress.command_started(label: label, argv: args, cwd: cwd)
      result = stream(args, cwd, env)
      report_finished(progress, label, result, started)
      result
    rescue StandardError => error
      report_error(progress, label, error)
      raise
    end

    def self.report_finished(progress, label, result, started)
      progress.command_finished(
        label: label, exit_code: exit_code(result.status),
        duration_ms: elapsed_milliseconds(started)
      )
    end

    def self.report_error(progress, label, error)
      progress.event(
        "command.error", "#{label} could not be completed",
        label: label, error_class: error.class.name
      )
    end

    def self.stream(args, cwd, env)
      stdout = +""
      stderr = +""
      status = nil
      Open3.popen3(env, *args, chdir: cwd) do |input, out, err, wait|
        status = read_streams(input, out, err, wait, stdout, stderr)
      end
      Result.new(stdout, stderr, status)
    end

    def self.read_streams(input, out, err, wait, stdout, stderr)
      input.close
      readers = [
        Thread.new { forward(out, stdout, $stdout) },
        Thread.new { forward(err, stderr, $stderr) }
      ]
      readers.each(&:value)
      wait.value
    end

    def self.forward(source, buffer, destination)
      source.each_line do |line|
        buffer << line
        destination.write(line)
        destination.flush
      end
    end

    def self.monotonic_time
      Process.clock_gettime(Process::CLOCK_MONOTONIC)
    end

    def self.elapsed_milliseconds(started)
      ((monotonic_time - started) * 1_000).round
    end

    def self.run(args, cwd:, env: {})
      result = capture(args, cwd: cwd, env: env)
      return result if result.status.success?

      tail = (result.stdout + result.stderr).lines.last(12).join
      raise Error, "command failed: #{args.join(" ")}\n#{tail}"
    end

    def self.exit_code(status)
      status.exitstatus || (128 + (status.termsig || 0))
    end
  end
end
