# frozen_string_literal: true

require_relative "test_helper"
require "fileutils"
require "open3"
require "tmpdir"

# Tests persistent repository storage and isolated worktree creation.
class RepositoryCacheTest < Minitest::Test
  class RecordingCache < AcceptanceKit::RepositoryCache
    attr_reader :commands

    private

    def git(*args)
      (@commands ||= []) << args
      super
    end
  end

  def test_reuses_bare_repository_without_fetching_again
    Dir.mktmpdir do |dir|
      source, revision = source_repo(dir)
      cache = RecordingCache.new(
        cache_root: File.join(dir, "cache"),
        state_root: File.join(dir, "state")
      )
      first = checkout(cache, source, revision, dir, "first")
      assert File.directory?(first)
      assert cache.commands.any? { |args| args.include?("fetch") }

      cache.commands.clear
      second = checkout(cache, source, revision, dir, "second")
      assert File.directory?(second)
      refute cache.commands.any? { |args| args.include?("fetch") }
      assert_equal common_dir(first), common_dir(second)
    end
  end

  def test_keeps_sha256_repository_format
    Dir.mktmpdir do |dir|
      source, revision = source_repo(dir, "sha256")
      cache = AcceptanceKit::RepositoryCache.new(
        cache_root: File.join(dir, "cache"),
        state_root: File.join(dir, "state")
      )
      path = checkout(cache, source, revision, dir, "sha256")
      assert_equal "sha256", git("-C", path, "rev-parse",
                                 "--show-object-format")
    end
  end

  def test_separates_repository_roles
    Dir.mktmpdir do |dir|
      cache = AcceptanceKit::RepositoryCache.new(
        cache_root: File.join(dir, "cache"),
        state_root: File.join(dir, "state")
      )
      url = "https://github.com/owner/project.git"
      suite = cache.repository_path("suites", url, "sha1")
      implementation = cache.repository_path("implementations", url, "sha1")
      refute_equal suite, implementation
    end
  end

  def test_rejects_a_cached_remote_change
    Dir.mktmpdir do |dir|
      source, revision = source_repo(dir)
      url = "file://#{source}"
      cache = AcceptanceKit::RepositoryCache.new(
        cache_root: File.join(dir, "cache"),
        state_root: File.join(dir, "state")
      )
      checkout(cache, url, revision, dir, "first")
      repository = cache.repository_path("implementations", url, "sha1")
      git("--git-dir=#{repository}", "remote", "set-url", "origin",
          "file:///different/repository")
      error = assert_raises(AcceptanceKit::Error) do
        checkout(cache, url, revision, dir, "second")
      end
      assert_equal "cached repository remote differs", error.message
    end
  end

  private

  def checkout(cache, source, revision, dir, name)
    url = source.start_with?("file://") ? source : "file://#{source}"
    cache.checkout(
      role: "implementations", url: url, revision: revision,
      workspace: File.join(dir, "worktrees"), name: name
    )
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
