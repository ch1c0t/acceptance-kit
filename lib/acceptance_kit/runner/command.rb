# frozen_string_literal: true

require "open3"

module AcceptanceKit
  # Runs external commands and captures their output and exit status.
  module Command
    Result = Struct.new(:stdout, :stderr, :status)
    Streams = Struct.new(:stdout, :stderr)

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
    rescue StandardError => e
      report_error(progress, label, e)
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
      buffers = Streams.new(+"", +"")
      status = nil
      Open3.popen3(env, *args, chdir: cwd) do |input, out, err, wait|
        status = read_streams(input, out, err, wait, buffers)
      end
      Result.new(buffers.stdout, buffers.stderr, status)
    end

    def self.read_streams(input, out, err, wait, buffers)
      input.close
      readers = [
        Thread.new { forward(out, buffers.stdout, $stdout) },
        Thread.new { forward(err, buffers.stderr, $stderr) }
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
