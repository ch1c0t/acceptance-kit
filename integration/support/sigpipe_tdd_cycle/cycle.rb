# frozen_string_literal: true

require "fileutils"
require "json"
require "open3"
require "rbconfig"

module SigpipeTddCycle
  # Runs prove, validates its bundle, and replays the generated script.
  class Cycle
    KIT_ROOT = File.expand_path("../../..", __dir__)

    attr_reader :kit_revision

    def initialize(root, suite)
      @root = root
      @suite = suite
      @kit_revision = git("rev-parse", "HEAD")
    end

    def prove
      run_kit("prove", *proof_arguments)
      JSON.parse(File.read(evidence_path))
    end

    def validate
      run_kit("validate-evidence", evidence_path)
    end

    def reproduce
      run_kit("reproduce", "--artifact-dir", File.join(@suite, "build"))
    end

    def preserve_artifact
      target = ENV["TDD_CYCLE_ARTIFACT_DIR"]
      return unless target && !target.empty?
      return unless File.directory?(File.join(@suite, "build"))

      FileUtils.rm_rf(target)
      FileUtils.mkdir_p(target)
      FileUtils.cp_r(File.join(@suite, "build"), target)
    end

    private

    def proof_arguments
      [
        "--root", @suite, "--manifest", ".acceptance-kit.yml",
        "--base", BASE_SHA, "--head", SUITE_SHA
      ]
    end

    def evidence_path
      File.join(@suite, "build", "acceptance.red-evidence.json")
    end

    def run_kit(*arguments)
      output, error, status = Open3.capture3(
        environment, RbConfig.ruby,
        File.join(KIT_ROOT, "bin/acceptance-kit"), *arguments
      )
      raise "#{output}\n#{error}" unless status.success?

      output
    end

    def environment
      {
        "ACCEPTANCE_KIT_REVISION" => @kit_revision,
        "ACCEPTANCE_CHANGE_ID" => "PR-29",
        "ACCEPTANCE_CHANGE_URL" => CHANGE_URL,
        "ACCEPTANCE_KIT_CACHE_HOME" => File.join(@root, "cache"),
        "ACCEPTANCE_KIT_STATE_HOME" => File.join(@root, "state")
      }
    end

    def git(*arguments)
      output, error, status = Open3.capture3(
        "git", *arguments, chdir: KIT_ROOT
      )
      raise error unless status.success?

      output.strip
    end
  end
end
