# frozen_string_literal: true

require_relative "test_helper"
require "fileutils"
require "open3"
require "tmpdir"

# Tests persistent repository storage and isolated worktree creation.
class RepositoryCacheTest < Minitest::Test
  def test_reuses_bare_repository_without_fetching_again
    Dir.mktmpdir do |dir|
      first, second, stamp = cached_worktrees(dir)
      assert_cached_worktrees(first, second, stamp)
    end
  end

  def test_serializes_concurrent_initialization
    Dir.mktmpdir do |dir|
      paths = parallel_worktrees(dir)
      assert_equal [true, true], paths.map { |path| File.directory?(path) }
    end
  end

  def test_keeps_sha256_repository_format
    Dir.mktmpdir do |dir|
      source, revision = source_repo(dir, "sha256")
      path = checkout(build_cache(dir), source, revision, dir, "sha256")
      assert_equal "sha256", git("-C", path, "rev-parse",
                                 "--show-object-format")
    end
  end

  def test_separates_repository_roles
    Dir.mktmpdir do |dir|
      cache = build_cache(dir)
      url = "https://github.com/owner/project.git"
      suite = cache.repository_path("suites", url, "sha1")
      impl = cache.repository_path("implementations", url, "sha1")
      refute_equal suite, impl
    end
  end

  def test_rejects_a_cached_remote_change
    Dir.mktmpdir do |dir|
      cache, source, revision = local_cache(dir)
      checkout(cache, source, revision, dir, "first")
      assert_remote_mismatch(cache, source, revision, dir)
    end
  end

  def cached_worktrees(dir)
    source, revision = source_repo(dir)
    cache = build_cache(dir)
    first = checkout(cache, source, revision, dir, "first")
    repository = cache.repository_path(
      "implementations", "file://#{source}", "sha1"
    )
    stamp = File.mtime(File.join(repository, "FETCH_HEAD"))
    sleep 0.02
    second = checkout(cache, source, revision, dir, "second")
    [first, second, [repository, stamp]]
  end

  def assert_cached_worktrees(first, second, data)
    repository, stamp = data
    assert File.directory?(first)
    assert File.directory?(second)
    assert_equal stamp, File.mtime(File.join(repository, "FETCH_HEAD"))
    assert_equal common_dir(first), common_dir(second)
  end

  def parallel_worktrees(dir)
    source, revision = source_repo(dir)
    cache = build_cache(dir)
    threads = %w[parallel-one parallel-two].map do |name|
      Thread.new { checkout(cache, source, revision, dir, name) }
    end
    threads.map(&:value)
  end

  def local_cache(dir)
    source, revision = source_repo(dir)
    [build_cache(dir), "file://#{source}", revision]
  end

  def assert_remote_mismatch(cache, source, revision, dir)
    change_remote(cache, source)
    error = assert_raises(AcceptanceKit::Error) do
      checkout(cache, source, revision, dir, "second")
    end
    assert_equal "cached repository remote differs", error.message
  end

  private

  def build_cache(dir)
    AcceptanceKit::RepositoryCache.new(
      cache_root: File.join(dir, "cache"),
      state_root: File.join(dir, "state")
    )
  end

  def change_remote(cache, source)
    url = source.start_with?("file://") ? source : "file://#{source}"
    repository = cache.repository_path("implementations", url, "sha1")
    git("--git-dir=#{repository}", "remote", "set-url", "origin",
        "file:///different/repository")
  end

  def checkout(cache, source, revision, dir, name)
    url = source.start_with?("file://") ? source : "file://#{source}"
    request = AcceptanceKit::RepositoryCache::Request.new(
      role: "implementations", url: url, revision: revision,
      workspace: File.join(dir, "worktrees"), name: name
    )
    cache.checkout(request)
  end

  def source_repo(dir, format = "sha1")
    source = File.join(dir, "source-#{format}")
    FileUtils.mkdir_p(source)
    git("init", "--object-format=#{format}", source)
    git("-C", source, "config", "user.name", "Cache Test")
    git("-C", source, "config", "user.email", "cache@example.test")
    File.write(File.join(source, "tracked"), "source")
    git("-C", source, "add", "tracked")
    git("-C", source, "commit", "-m", "fixture")
    [source, git("-C", source, "rev-parse", "HEAD")]
  end

  def common_dir(path)
    git("-C", path, "rev-parse", "--git-common-dir")
  end

  def git(*args)
    output, error, status = Open3.capture3("git", *args)
    assert status.success?, error
    output.strip
  end
end
