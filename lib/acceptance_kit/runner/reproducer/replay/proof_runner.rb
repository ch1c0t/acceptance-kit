# frozen_string_literal: true

require "open3"
require "rbconfig"

module AcceptanceKit
  # Runs prove from the pinned Kit checkout and retains combined output.
  class ReproductionProofRunner
    def initialize(config, workspace, proof_id = nil)
      @config = config
      @workspace = workspace
      @proof_id = proof_id
    end

    def call
      status = run_command
      puts "Reproduction logs: #{log_path}"
      status.exitstatus || 128 + (status.termsig || 0)
    end

    private

    def run_command
      File.open(log_path, "w") do |file|
        Open3.popen2e(environment, *command) do |input, output, wait|
          input.close
          output.each_line { |line| write_line(file, line) }
          wait.value
        end
      end
    end

    def write_line(file, line)
      $stdout.write(line)
      file.write(line)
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
        "ACCEPTANCE_KIT_STATE_HOME" => @workspace.state_home
      }
      change_id = @config["change_id"]
      values["ACCEPTANCE_CHANGE_ID"] = change_id if change_id && !change_id.empty?
      values
    end
  end
end
