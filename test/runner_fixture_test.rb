# frozen_string_literal: true

require_relative "test_helper"
require_relative "support/fixture_test_source"
require "fileutils"
require "open3"
require "tmpdir"

# Tests creation and caching of pinned known-bad fixtures.
class RunnerFixtureTest < Minitest::Test
  def test_builds_and_caches_pinned_fixture
    Dir.mktmpdir do |dir|
      source = FixtureTestSource.new(dir)
      binary = fixture_for(dir).build(source.proof("fixture.one"))
      assert_cached_binary(binary, dir)
    end
  end

  def test_checks_out_sha256_known_bad_repositories
    Dir.mktmpdir do |dir|
      source = FixtureTestSource.new(dir, format: "sha256")
      binary = fixture_for(dir).build(source.proof("fixture.sha256"))
      assert_equal "sha256", git("-C", fixture_root(binary),
                                 "rev-parse", "--show-object-format")
    end
  end

  def test_reuses_bare_repository_across_runner_invocations
    Dir.mktmpdir do |dir|
      first, second = build_across_runs(dir)
      assert_equal common_dir(fixture_root(first)),
                   common_dir(fixture_root(second))
    end
  end

  private

  def build_across_runs(dir)
    source = FixtureTestSource.new(dir)
    proof = source.proof("fixture.shared")
    cache = build_cache(dir)
    first = run_fixture(File.join(dir, "first"), proof, cache)
    second = run_fixture(File.join(dir, "second"), proof, cache)
    [first, second]
  end

  def run_fixture(work, proof, cache)
    AcceptanceKit::Fixture.new(work, repository_cache: cache).build(proof)
  end

  def fixture_for(dir)
    AcceptanceKit::Fixture.new(
      File.join(dir, "work"), repository_cache: build_cache(dir)
    )
  end

  def build_cache(dir)
    AcceptanceKit::RepositoryCache.new(
      cache_root: File.join(dir, "cache"),
      state_root: File.join(dir, "state")
    )
  end

  def assert_cached_binary(binary, dir)
    assert File.executable?(binary)
    log = File.join(dir, "work", "logs", "fixture.one.fixture.log")
    assert_includes File.read(log), "build 1"
  end

  def fixture_root(binary)
    File.dirname(File.dirname(binary))
  end

  def common_dir(path)
    git("-C", path, "rev-parse", "--git-common-dir")
  end

  def git(*args)
    output, error, status = Open3.capture3("git", *args)
    raise error unless status.success?

    output.strip
  end
end
