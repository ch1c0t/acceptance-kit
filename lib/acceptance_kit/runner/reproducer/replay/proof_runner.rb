# frozen_string_literal: true

require "open3"
require "rbconfig"
require_relative "outcome"

module AcceptanceKit
  # Runs prove from the pinned Kit checkout and retains combined output.
  class ReproductionProofRunner
    def initialize(config, workspace, proof_id = nil, progress: nil)
      @config = config
      @workspace = workspace
      @proof_id = proof_id
      @progress = progress || ProgressReporter.from_env
    end

    def call
      ReproductionProofOutcome.new(@workspace, @progress).call(execute)
    rescue StandardError => error
      report_error(error)
      raise
    ensure
      print_log_path
    end

    private

    def execute
      argv = command
      started = Command.monotonic_time
      @progress&.command_started(
        label: "pinned Acceptance Kit prove", argv: argv, cwd: Dir.pwd
      )
      status = run_command(argv)
      report_finished(status, started)
      status
    end

    def report_finished(status, started)
      @progress&.command_finished(
        label: "pinned Acceptance Kit prove",
        exit_code: Command.exit_code(status),
        duration_ms: Command.elapsed_milliseconds(started)
      )
    end

    def report_error(error)
      @progress&.event(
        "proof_runner.infrastructure_error",
        "Pinned proof runner could not complete",
        error_class: error.class.name
      )
    end

    def print_log_path
      puts "Reproduction logs: #{log_path}" if File.file?(log_path)
    end

    def run_command(argv)
      File.open(log_path, "w") do |file|
        Open3.popen2e(environment, *argv) do |input, output, wait|
          input.close
          output.each_line { |line| write_line(file, line) }
          wait.value
        end
      end
    end

    def write_line(file, line)
      $stdout.write(line)
      file.write(line)
      $stdout.flush
      file.flush
    end

    def log_path
      File.join(@workspace.path, "reproduction.log")
    end

    def command
      base_command.concat(proof_arguments)
    end

    def base_command
      suite = File.join(@workspace.path, "acceptance-suite")
      kit = File.join(@workspace.path, "acceptance-kit")
      [
        RbConfig.ruby, File.join(kit, "bin/acceptance-kit"), "prove",
        "--root", suite, "--manifest", @config.fetch("manifest_path"),
        "--base", @config.fetch("base_sha"), "--head", @config.fetch("head_sha")
      ]
    end

    def proof_arguments
      proof = @proof_id || ENV["ACCEPTANCE_REPRODUCE_PROOF"]
      proof && !proof.empty? ? ["--proof", proof] : []
    end

    def environment
      values = {
        "ACCEPTANCE_KIT_REVISION" => @config.fetch("kit_sha"),
        "ACCEPTANCE_CHANGE_URL" => @config.fetch("change_url"),
        "ACCEPTANCE_KIT_CACHE_HOME" => @workspace.cache_home,
        "ACCEPTANCE_KIT_STATE_HOME" => @workspace.state_home,
        ProgressReporter::ENVIRONMENT_KEY => progress_path
      }
      change_id = @config["change_id"]
      values["ACCEPTANCE_CHANGE_ID"] = change_id if change_id && !change_id.empty?
      values
    end

    def progress_path
      File.join(@workspace.path, "progress.jsonl")
    end
  end
end
