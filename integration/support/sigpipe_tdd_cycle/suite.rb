# frozen_string_literal: true

require "open3"

module SigpipeTddCycle
  SUITE_URL = "https://github.com/ch1c0t/alpine-agent-executor.acceptance.git"
  SUITE_SHA = "3d8a35944129f9a99a4d99aa1b649ffe0fc2367d6cc1a79fa9c2957882c0ddcc"
  BASE_SHA = "7b563300403ccbeba3dbd8d00fb500fc572b4848914684e3fee581b6ef372341"
  CHANGE_URL = "https://github.com/ch1c0t/alpine-agent-executor.acceptance/pull/29"
  FIXTURE_SHA = "e69a913fefcb4597fc8edcdf213c149d40ea74321770435c28848acf4a8a0423"
  PROOF_ID = "execution.default-sigpipe-disposition"
  TEST_PATH = "spec/acceptance/execution/signal_semantics_spec.rb"

  # Checks out the acceptance-suite PR head and its base commit.
  class Suite
    attr_reader :path

    def initialize(root)
      @path = File.join(root, "suite")
      checkout
    end

    private

    def checkout
      git("clone", "--no-checkout", SUITE_URL, @path)
      ref = "+refs/pull/29/head:refs/acceptance-kit/pr-29"
      git("-C", @path, "fetch", "origin", ref)
      git("-C", @path, "checkout", "--detach", SUITE_SHA)
      verify_revisions
    end

    def verify_revisions
      head = git("-C", @path, "rev-parse", "HEAD")
      raise "suite HEAD differs" unless head == SUITE_SHA

      parent = git("-C", @path, "rev-parse", "HEAD^")
      raise "suite base differs" unless parent == BASE_SHA
    end

    def git(*arguments)
      output, error, status = Open3.capture3("git", *arguments)
      raise error unless status.success?

      output.strip
    end
  end
end
