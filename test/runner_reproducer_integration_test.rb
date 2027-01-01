# frozen_string_literal: true

require_relative "test_helper"
require_relative "support/runner_reproducer_repositories"
require "open3"
require "rbconfig"
require "tmpdir"

# Exercises the standalone replay program against local Git remotes.
class RunnerReproducerIntegrationTest < Minitest::Test
  def setup
    @repositories = ReproductionGitRepositories.new
  end

  def test_reuses_cached_worktrees_after_the_pull_request_head_moves
    Dir.mktmpdir("reproducer-integration-") do |root|
      suite = @repositories.suite(root)
      kit = @repositories.kit(root)
      run_and_check(root, suite, kit)
    end
  end

  private

  def run_and_check(root, suite, kit)
    suite_url = "file://#{suite.fetch(:remote)}"
    kit_url = "file://#{kit.fetch(:remote)}"
    cache_home = File.join(root, "cache home")
    script = write_script(root, suite, kit, suite_url, kit_url)
    first = File.join(root, "first replay")
    second = File.join(root, "second replay")
    assert_replay(script, cache_home, first)
    assert_replay(script, cache_home, second)
    assert_shared_cache(cache_home, suite_url, kit_url, first, second)
    assert_replay_after_head_moves(script, cache_home, root, suite)
  end

  def write_script(root, suite, kit, suite_url, kit_url)
    path = File.join(root, "reproduction script.rb")
    source = AcceptanceKit::Reproducer.render(
      script_input(suite, kit, suite_url, kit_url)
    )
    File.write(path, source)
    path
  end

  def script_input(suite, kit, suite_url, kit_url)
    AcceptanceKit::Reproducer::Inputs.new(
      suite: "ch1c0t/example.acceptance", number: 24,
      base: suite.fetch(:base), head: suite.fetch(:head),
      kit: kit.fetch(:revision), manifest: ".acceptance-kit.yml",
      format: "sha1", change_id: "PR-24",
      change_url: "https://github.com/ch1c0t/example.acceptance/pull/24",
      suite_url: suite_url, kit_url: kit_url
    )
  end

  def assert_replay(script, cache_home, workspace)
    output, error, status = Open3.capture3(
      replay_environment(cache_home, workspace),
      RbConfig.ruby, script
    )
    assert_replay_result(output, error, status, workspace)
  end

  def replay_environment(cache_home, workspace)
    {
      "ACCEPTANCE_KIT_CACHE_HOME" => cache_home,
      "ACCEPTANCE_REPRODUCE_DIR" => workspace,
      "ACCEPTANCE_REPRODUCE_PROOF" => "proof.one"
    }
  end

  def assert_replay_result(output, error, status, workspace)
    assert status.success?, error
    assert_includes output, "fake prove"
    assert_includes output, "Reproduction logs:"
    assert File.file?(File.join(workspace, "reproduction.log"))
  end

  def assert_shared_cache(cache_home, suite_url, kit_url, first, second)
    cache = AcceptanceKit::RepositoryCache.new(cache_root: cache_home)
    workspaces = [first, second]
    assert_shared_repo(cache, "kit", kit_url, workspaces, "acceptance-kit")
    assert_shared_repo(cache, "suites", suite_url, workspaces, "acceptance-suite")
  end

  def assert_shared_repo(cache, role, url, workspaces, name)
    repository = cache.repository_path(role, url, "sha1")
    left = common_directory(workspaces.first, name)
    right = common_directory(workspaces.last, name)
    assert_equal File.expand_path(repository), left
    assert_equal left, right
  end

  def common_directory(workspace, name)
    path = File.join(workspace, name)
    @repositories.common_dir(path)
  end

  def assert_rejects_moved_head(script, cache_home, root, suite)
    @repositories.advance_suite(suite)
    workspace = File.join(root, "moved head replay")
    assert_replay(script, cache_home, workspace)
  end

  def run_after_head_move(script, cache_home, root)
    environment = {
      "ACCEPTANCE_KIT_CACHE_HOME" => cache_home,
      "ACCEPTANCE_REPRODUCE_DIR" => File.join(root, "moved head replay")
    }
    Open3.capture3(environment, RbConfig.ruby, script)
  end

  def assert_moved_head_rejected(output, error, status)
    refute status.success?, error
    assert_includes error + output, "PR head changed"
    refute_includes output, "fake prove"
  end
end
