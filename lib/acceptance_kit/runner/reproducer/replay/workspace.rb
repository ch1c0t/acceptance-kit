# frozen_string_literal: true

require "fileutils"
require "tmpdir"

module AcceptanceKit
  # Resolves cache, state, and retained replay workspace paths.
  class ReproductionWorkspace
    attr_reader :cache_home, :state_home, :path

    def initialize
      @cache_home = application_home(
        "ACCEPTANCE_KIT_CACHE_HOME", "XDG_CACHE_HOME", ".cache"
      )
      @state_home = application_home(
        "ACCEPTANCE_KIT_STATE_HOME", "XDG_STATE_HOME", ".local/state"
      )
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
end
