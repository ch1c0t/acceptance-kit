# frozen_string_literal: true

require_relative "test_helper"
require "fileutils"
require "open3"
require "tmpdir"

# Tests locking while multiple checkouts initialize one cached repository.
class RepositoryCacheConcurrencyTest < Minitest::Test
  def test_serializes_concurrent_initialization
    Dir.mktmpdir do |dir|
      paths = parallel_worktrees(dir)
      results = paths.map { |path| File.directory?(path) }
      assert_equal [true, true], results
    end
  end

  def test_separates_repository_roles
    cache = build_cache(Dir.tmpdir)
    url = "https://github.com/owner/project.git"
    suite = cache.repository_path("suites", url, "sha1")
    implementation = cache.repository_path("implementations", url, "sha1")
    refute_equal suite, implementation
  end

  private

  def parallel_worktrees(dir)
    source, revision = source_repo(dir)
    cache = build_cache(dir)
    threads = %w[parallel-one parallel-two].map do |name|
      Thread.new { checkout(cache, source, revision, dir, name) }
    end
    threads.map(&:value)
  end

  def build_cache(dir)
    AcceptanceKit::RepositoryCache.new(
      cache_root: File.join(dir, "cache"),
      state_root: File.join(dir, "state")
    )
  end

  def checkout(cache, source, revision, dir, name)
    url = "file://#{source}"
    request = AcceptanceKit::RepositoryCache::Request.new(
      role: "implementations", url: url, revision: revision,
      workspace: File.join(dir, "worktrees"), name: name
    )
    cache.checkout(request)
  end

  def source_repo(dir)
    source = File.join(dir, "source")
    FileUtils.mkdir_p(source)
    git("init", source)
    git("-C", source, "config", "user.name", "Cache Test")
    git("-C", source, "config", "user.email", "cache@example.test")
    File.write(File.join(source, "tracked"), "source")
    git("-C", source, "add", "tracked")
    git("-C", source, "commit", "-m", "fixture")
    [source, git("-C", source, "rev-parse", "HEAD")]
  end

  def git(*args)
    output, error, status = Open3.capture3("git", *args)
    raise error unless status.success?

    output.strip
  end
end
