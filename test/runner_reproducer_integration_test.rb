# frozen_string_literal: true

require_relative "test_helper"
require "fileutils"
require "open3"
require "rbconfig"
require "tmpdir"

# Exercises the standalone replay program against local Git remotes.
class RunnerReproducerIntegrationTest < Minitest::Test
  def test_reuses_cached_worktrees_and_rejects_a_moved_pull_request_head
    Dir.mktmpdir("reproducer-integration-") do |root|
      suite = suite_repository(root)
      kit = kit_repository(root)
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
    assert_rejects_moved_head(script, cache_home, root, suite)
  end

  def write_script(root, suite, kit, suite_url, kit_url)
    input = AcceptanceKit::Reproducer::Inputs.new(
      suite: "ch1c0t/example.acceptance", number: 24,
      base: suite.fetch(:base), head: suite.fetch(:head),
      kit: kit.fetch(:revision), manifest: ".acceptance-kit.yml",
      format: "sha1", change_id: "PR-24",
      change_url: "https://github.com/ch1c0t/example.acceptance/pull/24",
      suite_url: suite_url, kit_url: kit_url
    )
    path = File.join(root, "reproduction script.rb")
    File.write(path, AcceptanceKit::Reproducer.render(input))
    path
  end

  def assert_replay(script, cache_home, workspace)
    output, error, status = Open3.capture3(
      {
        "ACCEPTANCE_KIT_CACHE_HOME" => cache_home,
        "ACCEPTANCE_REPRODUCE_DIR" => workspace,
        "ACCEPTANCE_REPRODUCE_PROOF" => "proof.one"
      },
      RbConfig.ruby, script
    )
    assert status.success?, error
    assert_includes output, "fake prove"
    assert_includes output, "Reproduction logs:"
    assert File.file?(File.join(workspace, "reproduction.log"))
  end

  def assert_shared_cache(cache_home, suite_url, kit_url, first, second)
    cache = AcceptanceKit::RepositoryCache.new(cache_root: cache_home)
    kit_repo = cache.repository_path("kit", kit_url, "sha1")
    suite_repo = cache.repository_path("suites", suite_url, "sha1")
    assert_shared_worktree(kit_repo, first, second, "acceptance-kit")
    assert_shared_worktree(suite_repo, first, second, "acceptance-suite")
  end

  def assert_shared_worktree(repository, first, second, name)
    left = common_dir(File.join(first, name))
    right = common_dir(File.join(second, name))
    assert_equal File.expand_path(repository), left
    assert_equal left, right
  end

  def assert_rejects_moved_head(script, cache_home, root, suite)
    update_suite_head(suite)
    output, error, status = Open3.capture3(
      {
        "ACCEPTANCE_KIT_CACHE_HOME" => cache_home,
        "ACCEPTANCE_REPRODUCE_DIR" => File.join(root, "moved head replay")
      },
      RbConfig.ruby, script
    )
    refute status.success?, error
    assert_includes error + output, "PR head changed"
    refute_includes output, "fake prove"
  end

  def update_suite_head(suite)
    work = suite.fetch(:work)
    remote = suite.fetch(:remote)
    write_new_suite_commit(work)
    git("-C", work, "push", remote, "HEAD:refs/heads/main")
    revision = git("-C", work, "rev-parse", "HEAD")
    git("--git-dir=#{remote}", "update-ref", "refs/pull/24/head", revision)
  end

  def write_new_suite_commit(work)
    File.write(File.join(work, "changed-again"), "moved\n")
    git("-C", work, "add", "changed-again")
    git("-C", work, "commit", "-m", "move PR head")
  end

  def suite_repository(root)
    work, remote, base, head = source_repository(root, "suite")
    git("--git-dir=#{remote}", "update-ref", "refs/pull/24/head", head)
    { work: work, remote: remote, base: base, head: head }
  end

  def kit_repository(root)
    work = File.join(root, "kit work")
    remote = File.join(root, "kit-remote.git")
    FileUtils.mkdir_p(File.join(work, "bin"))
    git("init", "--quiet", work)
    configure_git(work)
    File.write(
      File.join(work, "bin/acceptance-kit"),
      "puts 'fake prove: ' + ARGV.join(' ')\n"
    )
    git("-C", work, "add", "bin/acceptance-kit")
    git("-C", work, "commit", "-m", "fake kit")
    revision = git("-C", work, "rev-parse", "HEAD")
    git("init", "--bare", "--quiet", remote)
    git("-C", work, "push", remote, "HEAD:refs/heads/main")
    { remote: remote, revision: revision }
  end

  def source_repository(root, name)
    work = File.join(root, "#{name} work")
    remote = File.join(root, "#{name}-remote.git")
    FileUtils.mkdir_p(work)
    git("init", "--quiet", work)
    configure_git(work)
    File.write(File.join(work, "source"), "base\n")
    git("-C", work, "add", "source")
    git("-C", work, "commit", "-m", "base")
    base = git("-C", work, "rev-parse", "HEAD")
    File.write(File.join(work, "source"), "head\n")
    git("-C", work, "commit", "-am", "head")
    head = git("-C", work, "rev-parse", "HEAD")
    git("init", "--bare", "--quiet", remote)
    git("-C", work, "push", remote, "HEAD:refs/heads/main")
    [work, remote, base, head]
  end

  def configure_git(path)
    git("-C", path, "config", "user.name", "Reproduction Test")
    git("-C", path, "config", "user.email", "replay@example.test")
  end

  def common_dir(path)
    value = git("-C", path, "rev-parse", "--git-common-dir")
    File.expand_path(value, path)
  end

  def git(*args)
    output, error, status = Open3.capture3("git", *args)
    assert status.success?, error
    output.strip
  end
end
