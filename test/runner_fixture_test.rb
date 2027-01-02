# frozen_string_literal: true

require_relative "test_helper"
require "fileutils"
require "open3"
require "tmpdir"

# Tests creation and caching of pinned known-bad fixtures.
class RunnerFixtureTest < Minitest::Test
  def test_builds_and_caches_pinned_fixture
    Dir.mktmpdir do |dir|
      source = source_repo(dir)
      proof = { "id" => "fixture.one",
                "known_bad" => target(source, commit(source)) }
      fixture = AcceptanceKit::Fixture.new(
        File.join(dir, "work"), repository_cache: build_cache(dir)
      )
      binary = fixture.build(proof)
      assert_cached_binary(binary, dir)
    end
  end

  def test_reports_fixture_checkout_and_build_commands
    Dir.mktmpdir do |dir|
      source = source_repo(dir)
      proof = { "id" => "fixture.progress",
                "known_bad" => target(source, commit(source)) }
      log = File.join(dir, "progress.jsonl")
      progress = AcceptanceKit::ProgressReporter.new(log_path: log)
      cache = build_cache(dir, progress: progress)
      fixture = AcceptanceKit::Fixture.new(
        File.join(dir, "work"), repository_cache: cache, progress: progress
      )
      capture_io { fixture.build(proof) }
      events = File.readlines(log).map do |line|
        JSON.parse(line).fetch("event")
      end

      assert_includes events, "fixture.started"
      assert_includes events, "repository.checkout.started"
      assert_includes events, "repository.cache.miss"
      assert_includes events, "repository.worktree.finished"
      assert_includes events, "fixture.ready"
      assert_equal 3, events.count("command.started")
      assert_equal 3, events.count("command.finished")
    end
  end

  def test_checks_out_sha256_known_bad_repositories
    Dir.mktmpdir do |dir|
      binary = build_fixture(dir, "sha256")
      root = fixture_root(binary)
      assert_equal "sha256", git("-C", root, "rev-parse",
                                 "--show-object-format")
    end
  end

  def test_reuses_bare_repository_across_runner_invocations
    Dir.mktmpdir do |dir|
      first, second = build_across_runs(dir)
      assert_equal common_dir(fixture_root(first)),
                   common_dir(fixture_root(second))
    end
  end

  def build_across_runs(dir)
    source = source_repo(dir)
    proof = { "id" => "fixture.shared",
              "known_bad" => target(source, commit(source)) }
    cache = build_cache(dir)
    first = run_fixture(File.join(dir, "first"), proof, cache)
    second = run_fixture(File.join(dir, "second"), proof, cache)
    [first, second]
  end

  def run_fixture(work, proof, cache)
    AcceptanceKit::Fixture.new(
      work, repository_cache: cache
    ).build(proof)
  end

  def build_fixture(dir, format)
    source = source_repo(dir, format: format)
    proof = { "id" => "fixture.#{format}",
              "known_bad" => target(source, commit(source)) }
    run_fixture(File.join(dir, "work"), proof, build_cache(dir))
  end

  def build_cache(dir, progress: nil)
    AcceptanceKit::RepositoryCache.new(
      cache_root: File.join(dir, "cache"),
      state_root: File.join(dir, "state"), progress: progress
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

  def source_repo(dir, format: "sha1")
    source = File.join(dir, "source")
    FileUtils.mkdir_p(source)
    git("init", "--object-format=#{format}", source)
    git("-C", source, "config", "user.name", "Fixture")
    git("-C", source, "config", "user.email", "fixture@example.test")
    File.write(File.join(source, "marker"), "fixture")
    git("-C", source, "add", "marker")
    git("-C", source, "commit", "-m", "fixture")
    source
  end

  def commit(source)
    git("-C", source, "rev-parse", "HEAD")
  end

  def target(source, revision)
    { "repository" => "owner/project",
      "clone_url" => "file://#{source}", "revision" => revision,
      "build" => [["mkdir", "-p", "out"], ["touch", "out/app"],
                  ["chmod", "+x", "out/app"]], "artifact" => "out/app" }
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
