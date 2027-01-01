# frozen_string_literal: true

require_relative "test_helper"
require "fileutils"
require "open3"
require "tmpdir"

# Tests persistent repository storage and isolated worktree creation.
class RepositoryCacheTest < Minitest::Test
  def test_reuses_bare_repository_without_fetching_again
    Dir.mktmpdir do |dir|
      source, revision = source_repo(dir)
      cache = build_cache(dir)
      first = checkout(cache, source, revision, dir, "first")
      repository = cache.repository_path(
        "implementations", "file://#{source}", "sha1"
      )
      fetched_at = File.mtime(File.join(repository, "FETCH_HEAD"))
      sleep 0.02
      second = checkout(cache, source, revision, dir, "second")
      assert File.directory?(first)
      assert File.directory?(second)
      assert_equal fetched_at, File.mtime(File.join(repository, "FETCH_HEAD"))
      assert_equal common_dir(first), common_dir(second)
    end
  end

  def test_serializes_concurrent_initialization
    Dir.mktmpdir do |dir|
      source, revision = source_repo(dir)
      cache = build_cache(dir)
      first = Thread.new do
        checkout(cache, source, revision, dir, "parallel-one")
      end
      second = Thread.new do
        checkout(cache, source, revision, dir, "parallel-two")
      end
      assert File.directory?(first.value)
      assert File.directory?(second.value)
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
      source, revision = source_repo(dir)
      url = "file://#{source}"
      cache = build_cache(dir)
      checkout(cache, url, revision, dir, "first")
      change_remote(cache, url)
      error = assert_raises(AcceptanceKit::Error) do
        checkout(cache, url, revision, dir, "second")
      end
      assert_equal "cached repository remote differs", error.message
    end
  end

  private

  def build_cache(dir)
    AcceptanceKit::RepositoryCache.new(
      cache_root: File.join(dir, "cache"),
      state_root: File.join(dir, "state")
    )
  end

  def change_remote(cache, url)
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
