# frozen_string_literal: true

require "fileutils"
require "json"
require "open3"

# Prepares and verifies the Git repositories used by archive tests.
class SourceArchiveFixtureCache
  def initialize(root, implementation_url, implementation_remote)
    @implementation_url = implementation_url
    @implementation_remote = implementation_remote
    @cache = AcceptanceKit::RepositoryCache.new(
      cache_root: File.join(root, "source-cache")
    )
  end

  attr_reader :cache

  def prepare_implementation
    path = cache.repository_path(
      "implementations", @implementation_url, "sha1"
    )
    FileUtils.mkdir_p(File.dirname(path))
    git("clone", "--bare", @implementation_remote, path)
  end

  def seed(archive, fixture)
    cache_home = File.join(File.dirname(archive), "replay-cache")
    config = replay_config(fixture)
    metadata = read_metadata(archive)
    with_archive(archive) do
      AcceptanceKit::ReproductionSourceArchive.new(
        config, cache_home, metadata.fetch("source_archive_sha256")
      ).call
    end
    assert_cached(cache_home, "suites", config.fetch("suite_url"),
                  fixture.suite.fetch(:head))
    assert_cached(cache_home, "suites", config.fetch("suite_url"),
                  fixture.suite.fetch(:base))
    assert_cached(cache_home, "kit", config.fetch("kit_url"),
                  fixture.kit.fetch(:revision))
    assert_cached(cache_home, "implementations", @implementation_url,
                  fixture.implementation.fetch(:head))
  end

  private

  def replay_config(fixture)
    repository = fixture.files.suite_repository
    {
      "suite_repository" => repository,
      "suite_url" => "https://github.com/#{repository}.git",
      "base_sha" => fixture.suite.fetch(:base),
      "head_sha" => fixture.suite.fetch(:head),
      "kit_url" => "https://github.com/ch1c0t/acceptance-kit.git",
      "kit_sha" => fixture.kit.fetch(:revision)
    }
  end

  def read_metadata(archive)
    path = File.join(File.dirname(archive), "acceptance.red-reproduction.json")
    JSON.parse(File.read(path))
  end

  def with_archive(archive)
    previous = ENV["ACCEPTANCE_REPRODUCE_SOURCE_ARCHIVE"]
    ENV["ACCEPTANCE_REPRODUCE_SOURCE_ARCHIVE"] = archive
    yield
  ensure
    ENV["ACCEPTANCE_REPRODUCE_SOURCE_ARCHIVE"] = previous
  end

  def assert_cached(cache_home, role, url, revision)
    repository = AcceptanceKit::RepositoryCache.new(
      cache_root: cache_home
    ).repository_path(role, url, "sha1")
    git("--git-dir=#{repository}", "cat-file", "-e", "#{revision}^{commit}")
  end

  def git(*args)
    output, error, status = Open3.capture3("git", *args)
    raise error unless status.success?
    output.strip
  end
end
