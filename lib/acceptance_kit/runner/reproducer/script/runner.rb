# frozen_string_literal: true

module AcceptanceKit
  # Runs a standalone replay using the Kit's embedded repository cache.
  class ReproductionRunner
    def initialize(config)
      @config = config
    end

    def call
      verify_runtime
      cache_home = application_home("ACCEPTANCE_KIT_CACHE_HOME",
                                    "XDG_CACHE_HOME", ".cache")
      state_home = application_home("ACCEPTANCE_KIT_STATE_HOME",
                                    "XDG_STATE_HOME", ".local/state")
      workspace = workspace_path(state_home)
      cache = RepositoryCache.new(
        cache_root: cache_home, state_root: state_home
      )
      puts "Reproduction workspace: #{workspace}"
      puts "Repository cache: #{File.join(cache_home, "repositories")}"
      puts "Pinned Acceptance Kit: #{@config.fetch("kit_sha")}"
      puts "Pinned suite head: #{@config.fetch("head_sha")}"
      cache.checkout(kit_request(workspace))
      cache.checkout(suite_request(workspace))
      run_proof(workspace, state_home)
    end

    private

    def verify_runtime
      expected = @config.fetch("expected_ruby")
      raise Error, "Expected Ruby #{expected}; found #{RUBY_VERSION}" unless
        RUBY_VERSION == expected

      _output, _error, status = Open3.capture3("git", "--version")
      raise Error, "Git is required for RED reproduction" unless status.success?
    end

    def application_home(custom, xdg, fallback)
      value = ENV[custom]
      return File.expand_path(value) if value && !value.empty?

      base = ENV[xdg]
      base = File.join(Dir.home, fallback) if !base || base.empty?
      File.join(File.expand_path(base), "acceptance-kit")
    end

    def workspace_path(state_home)
      requested = ENV["ACCEPTANCE_REPRODUCE_DIR"]
      if requested && !requested.empty?
        path = File.expand_path(requested)
        FileUtils.mkdir_p(path)
        return path
      end

      root = File.join(state_home, "reproductions")
      FileUtils.mkdir_p(root)
      Dir.mktmpdir("reproduction-", root)
    end

    def kit_request(workspace)
      RepositoryCache::Request.new(
        role: "kit", url: @config.fetch("kit_url"),
        revision: @config.fetch("kit_sha"),
        workspace: workspace, name: "acceptance-kit"
      )
    end

    def suite_request(workspace)
      number = @config.fetch("pull_request_number")
      ref = "refs/acceptance-kit/pull-requests/#{number}/head"
      spec = "+refs/pull/#{number}/head:#{ref}"
      RepositoryCache::Request.new(
        role: "suites", url: @config.fetch("suite_url"),
        revision: @config.fetch("head_sha"),
        revisions: [@config.fetch("base_sha")],
        refspecs: [spec], expected_refs: { ref => @config.fetch("head_sha") },
        workspace: workspace, name: "acceptance-suite"
      )
    end

    def run_proof(workspace, state_home)
      suite = File.join(workspace, "acceptance-suite")
      kit = File.join(workspace, "acceptance-kit")
      command = proof_command(kit, suite)
      log = File.join(workspace, "reproduction.log")
      status = run_command(command, run_environment(state_home), log)
      puts "Reproduction logs: #{log}"
      status.exitstatus || 128 + status.termsig
    end

    def proof_command(kit, suite)
      command = [
        RbConfig.ruby, File.join(kit, "bin/acceptance-kit"), "prove",
        "--root", suite, "--manifest", @config.fetch("manifest_path"),
        "--base", @config.fetch("base_sha"), "--head", @config.fetch("head_sha")
      ]
      proof = ENV["ACCEPTANCE_REPRODUCE_PROOF"]
      command.concat(["--proof", proof]) if proof && !proof.empty?
      command
    end

    def run_environment(state_home)
      values = {
        "ACCEPTANCE_KIT_REVISION" => @config.fetch("kit_sha"),
        "ACCEPTANCE_CHANGE_URL" => @config.fetch("change_url"),
        "ACCEPTANCE_KIT_CACHE_HOME" =>
          application_home("ACCEPTANCE_KIT_CACHE_HOME", "XDG_CACHE_HOME", ".cache"),
        "ACCEPTANCE_KIT_STATE_HOME" => state_home
      }
      change_id = @config["change_id"]
      values["ACCEPTANCE_CHANGE_ID"] = change_id if change_id && !change_id.empty?
      values
    end

    def run_command(command, environment, log)
      File.open(log, "w") do |file|
        Open3.popen2e(environment, *command) do |input, output, wait|
          input.close
          output.each_line do |line|
            $stdout.write(line)
            file.write(line)
          end
          wait.value
        end
      end
    end
  end
end
