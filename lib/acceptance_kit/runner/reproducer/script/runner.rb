# frozen_string_literal: true

module AcceptanceKit
  # Coordinates pinned checkout and proof replay for a standalone script.
  class ReproductionRunner
    def initialize(config)
      @config = config
    end

    def call
      verify_runtime
      workspace = ReproductionWorkspace.new
      announce(workspace)
      @source_archive = ReproductionSourceArchive.new(
        @config, workspace.cache_home, SOURCE_ARCHIVE_SHA256
      ).call
      checkout_repositories(workspace)
      ReproductionProofRunner.new(@config, workspace).call
    end

    private

    def verify_runtime
      verify_ruby
      verify_git
    end

    def verify_ruby
      expected = @config.fetch("expected_ruby")
      raise Error, "Expected Ruby #{expected}; found #{RUBY_VERSION}" unless
        expected == RUBY_VERSION
    end

    def verify_git
      _output, _error, status = Open3.capture3("git", "--version")
      raise Error, "Git is required for RED reproduction" unless status.success?
    end

    def announce(workspace)
      puts "Reproduction workspace: #{workspace.path}"
      puts "Repository cache: #{File.join(workspace.cache_home, "repositories")}"
      puts "Pinned Acceptance Kit: #{@config.fetch("kit_sha")}"
      puts "Pinned suite head: #{@config.fetch("head_sha")}"
    end

    def checkout_repositories(workspace)
      cache = RepositoryCache.new(
        cache_root: workspace.cache_home, state_root: workspace.state_home
      )
      cache.checkout(kit_request(workspace.path))
      cache.checkout(suite_request(workspace.path))
    end

    def kit_request(workspace)
      RepositoryCache::Request.new(
        role: "kit", url: @config.fetch("kit_url"),
        revision: @config.fetch("kit_sha"),
        workspace: workspace, name: "acceptance-kit"
      )
    end

    def suite_request(workspace)
      refspecs, refs = pull_request_refs
      RepositoryCache::Request.new(
        role: "suites", url: @config.fetch("suite_url"),
        revision: @config.fetch("head_sha"),
        revisions: [@config.fetch("base_sha")],
        refspecs: refspecs, expected_refs: refs,
        workspace: workspace, name: "acceptance-suite"
      )
    end

    def pull_request_refs
      return [[], {}] if @source_archive

      number = @config.fetch("pull_request_number")
      ref = "refs/acceptance-kit/pull-requests/#{number}/head"
      spec = "+refs/pull/#{number}/head:#{ref}"
      [[spec], { ref => @config.fetch("head_sha") }]
    end
  end

  # Resolves application cache/state paths and the retained replay directory.
  class ReproductionWorkspace
    attr_reader :cache_home, :state_home, :path

    def initialize
      @cache_home = application_home("ACCEPTANCE_KIT_CACHE_HOME",
                                     "XDG_CACHE_HOME", ".cache")
      @state_home = application_home("ACCEPTANCE_KIT_STATE_HOME",
                                     "XDG_STATE_HOME", ".local/state")
      @path = workspace_path
    end

    private

    def application_home(custom, xdg, fallback)
      value = ENV[custom]
      return File.expand_path(value) if value && !value.empty?

      base = ENV[xdg]
      base = File.join(Dir.home, fallback) if !base || base.empty?
      File.join(File.expand_path(base), "acceptance-kit")
    end

    def workspace_path
      requested = ENV["ACCEPTANCE_REPRODUCE_DIR"]
      return prepare_workspace(requested) if requested && !requested.empty?

      root = File.join(@state_home, "reproductions")
      FileUtils.mkdir_p(root)
      Dir.mktmpdir("reproduction-", root)
    end

    def prepare_workspace(requested)
      path = File.expand_path(requested)
      FileUtils.mkdir_p(path)
      path
    end
  end

  # Runs prove with argv-safe arguments and retains its combined output.
  class ReproductionProofRunner
    def initialize(config, workspace)
      @config = config
      @workspace = workspace
    end

    def call
      status = run_command
      puts "Reproduction logs: #{log_path}"
      status.exitstatus || 128 + status.termsig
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
      proof = ENV["ACCEPTANCE_REPRODUCE_PROOF"]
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
