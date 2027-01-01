# frozen_string_literal: true

require_relative "test_helper"
require_relative "support/runner_reproducer_repositories"
require_relative "../lib/acceptance_kit/runner/reproducer/script/archive"
require "digest"
require "fileutils"
require "open3"
require "tmpdir"

# Tests creation and offline restoration of pinned Git source archives.
class SourceArchiveTest < Minitest::Test
  def setup
    @repositories = ReproductionGitRepositories.new
  end

  def test_archives_pinned_repositories_and_seeds_the_replay_cache
    Dir.mktmpdir("source-archive-") do |directory|
      prepare_inputs(directory)
      first = build_archive
      first_digest = Digest::SHA256.file(first).hexdigest
      archive = build_archive
      assert_equal first_digest, Digest::SHA256.file(archive).hexdigest
      assert_archive_metadata(archive)
      seed_replay_cache(archive)
    end
  end

  def test_rejects_source_urls_with_credentials
    Dir.mktmpdir("source-archive-") do |directory|
      prepare_inputs(directory)
      proof = @manifest.fetch("proofs").first
      proof["known_bad"]["clone_url"] =
        "https://token@github.com/ch1c0t/example-project.git"
      File.write(@manifest_path, YAML.dump(@manifest))
      error = assert_raises(AcceptanceKit::Error) { build_archive }
      assert_includes error.message, "credentials or parameters"
    end
  end

  private

  def prepare_inputs(directory)
    @suite = @repositories.suite(directory)
    @kit = @repositories.kit(directory)
    @implementation = @repositories.implementation(directory)
    @suite_repository = "ch1c0t/example-suite.acceptance"
    @implementation_repository = "ch1c0t/example-project"
    @implementation_url =
      "https://github.com/#{@implementation_repository}.git"
    @cache = AcceptanceKit::RepositoryCache.new(
      cache_root: File.join(directory, "source-cache")
    )
    prepare_implementation_cache
    prepare_manifest
    prepare_evidence
    prepare_reproducer
  end

  def prepare_implementation_cache
    path = @cache.repository_path(
      "implementations", @implementation_url, "sha1"
    )
    FileUtils.mkdir_p(File.dirname(path))
    git("clone", "--bare", @implementation.fetch(:remote), path)
  end

  def prepare_manifest
    @manifest = YAML.safe_load_file(
      File.join(ROOT, "examples/proof-manifest.yml"), aliases: false
    )
    @manifest["suite"]["repository"] = @suite_repository
    @manifest["acceptance_kit"]["revision"] = @kit.fetch(:revision)
    proof = @manifest.fetch("proofs").first
    proof["known_bad"]["repository"] = @implementation_repository
    proof["known_bad"]["revision"] = @implementation.fetch(:head)
    proof["known_bad"]["clone_url"] = @implementation_url
    @manifest_path = File.join(@suite.fetch(:work), ".acceptance-kit.yml")
    File.write(@manifest_path, YAML.dump(@manifest))
  end

  def prepare_evidence
    path = File.join(ROOT, "examples/red-evidence.json")
    @evidence = JSON.parse(File.read(path))
    suite = @evidence.fetch("suite")
    suite["repository"] = @suite_repository
    suite["revision"] = @suite.fetch(:head)
    suite["base_revision"] = @suite.fetch(:base)
    change = @evidence.fetch("change")
    change["repository"] = @suite_repository
    change["revision"] = @suite.fetch(:head)
    change["url"] = "https://github.com/#{@suite_repository}/pull/24"
    run = @evidence.fetch("run")
    run["kit_revision"] = @kit.fetch(:revision)
    run["ruby_version"] = RUBY_VERSION
    target = @evidence.fetch("proofs").first.fetch("known_bad")
    target["repository"] = @implementation_repository
    target["revision"] = @implementation.fetch(:head)
    @evidence_path = File.join(
      @suite.fetch(:work), "build/acceptance.red-evidence.json"
    )
    FileUtils.mkdir_p(File.dirname(@evidence_path))
    File.write(@evidence_path, JSON.pretty_generate(@evidence))
  end

  def prepare_reproducer
    options = Struct.new(
      :change_url, :change_id, :kit_revision, :base, :head, :manifest
    ).new(
      @evidence.dig("change", "url"), @evidence.dig("change", "id"), @kit.fetch(:revision),
      @suite.fetch(:base), @suite.fetch(:head), ".acceptance-kit.yml"
    )
    AcceptanceKit::Reproducer.write(
      @suite.fetch(:work), options, @manifest
    )
  end

  def build_archive
    output = File.join(
      @suite.fetch(:work), "build/acceptance.red-source-archive.tar.gz"
    )
    AcceptanceKit::SourceArchive.new(
      root: @suite.fetch(:work), kit_root: @kit.fetch(:work),
      manifest: @manifest_path, evidence: @evidence_path, output: output,
      repository_cache: @cache
    ).call
  end

  def assert_archive_metadata(archive)
    metadata_path = File.join(
      File.dirname(archive), "acceptance.red-reproduction.json"
    )
    script_path = File.join(
      File.dirname(archive), "acceptance.red-reproduce.rb"
    )
    metadata = JSON.parse(File.read(metadata_path))
    assert_equal Digest::SHA256.file(archive).hexdigest,
                 metadata.fetch("source_archive_sha256")
    assert_equal Digest::SHA256.file(script_path).hexdigest,
                 metadata.fetch("script_sha256")
  end

  def seed_replay_cache(archive)
    cache_home = File.join(File.dirname(archive), "replay-cache")
    metadata = JSON.parse(File.read(
      File.join(File.dirname(archive), "acceptance.red-reproduction.json")
    ))
    config = {
      "suite_repository" => @suite_repository,
      "suite_url" => "https://github.com/#{@suite_repository}.git",
      "base_sha" => @suite.fetch(:base),
      "head_sha" => @suite.fetch(:head),
      "kit_url" => "https://github.com/ch1c0t/acceptance-kit.git",
      "kit_sha" => @kit.fetch(:revision)
    }
    previous = ENV["ACCEPTANCE_REPRODUCE_SOURCE_ARCHIVE"]
    ENV["ACCEPTANCE_REPRODUCE_SOURCE_ARCHIVE"] = archive
    assert AcceptanceKit::ReproductionSourceArchive.new(
      config, cache_home, metadata.fetch("source_archive_sha256")
    ).call
    assert_cached_revision(cache_home, "suites", config.fetch("suite_url"),
                           @suite.fetch(:head))
    assert_cached_revision(cache_home, "suites", config.fetch("suite_url"),
                           @suite.fetch(:base))
    assert_cached_revision(cache_home, "kit", config.fetch("kit_url"),
                           @kit.fetch(:revision))
    assert_cached_revision(cache_home, "implementations",
                           @implementation_url, @implementation.fetch(:head))
  ensure
    ENV["ACCEPTANCE_REPRODUCE_SOURCE_ARCHIVE"] = previous
  end

  def assert_cached_revision(cache_home, role, url, revision)
    cache = AcceptanceKit::RepositoryCache.new(cache_root: cache_home)
    repository = cache.repository_path(role, url, "sha1")
    git("--git-dir=#{repository}", "cat-file", "-e", "#{revision}^{commit}")
  end

  def git(*args)
    output, error, status = Open3.capture3("git", *args)
    assert status.success?, error
    output.strip
  end
end
