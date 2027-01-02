# frozen_string_literal: true

require_relative "test_helper"
require_relative "support/fixture_test_source"
require "json"
require "tmpdir"

# Tests fixture setup and build events in the replay progress stream.
class RunnerFixtureProgressTest < Minitest::Test
  def test_reports_fixture_checkout_and_build_commands
    Dir.mktmpdir do |dir|
      source = FixtureTestSource.new(dir)
      progress = progress_reporter(dir)
      fixture = fixture_with_progress(dir, progress)
      capture_io { fixture.build(source.proof("fixture.progress")) }
      assert_fixture_events(dir)
    end
  end

  private

  def progress_reporter(dir)
    AcceptanceKit::ProgressReporter.new(
      log_path: File.join(dir, "progress.jsonl")
    )
  end

  def fixture_with_progress(dir, progress)
    cache = AcceptanceKit::RepositoryCache.new(
      cache_root: File.join(dir, "cache"),
      state_root: File.join(dir, "state"), progress: progress
    )
    AcceptanceKit::Fixture.new(
      File.join(dir, "work"), repository_cache: cache, progress: progress
    )
  end

  def assert_fixture_events(dir)
    events = read_events(dir)
    %w[
      fixture.started repository.checkout.started repository.cache.miss
      repository.worktree.finished fixture.ready
    ].each { |name| assert_includes events, name }
    assert_equal 3, events.count("command.started")
    assert_equal 3, events.count("command.finished")
  end

  def read_events(dir)
    path = File.join(dir, "progress.jsonl")
    File.readlines(path).map { |line| JSON.parse(line).fetch("event") }
  end
end
