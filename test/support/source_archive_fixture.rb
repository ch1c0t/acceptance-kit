# frozen_string_literal: true

require_relative "source_archive_fixture_files"
require_relative "source_archive_fixture_cache"
require_relative "runner_reproducer_repositories"

# Owns the repositories and paths for one source archive test case.
class SourceArchiveTestFixture
  attr_reader :suite, :kit, :implementation, :files

  def initialize(root)
    repositories = ReproductionGitRepositories.new
    @suite = repositories.suite(root)
    @kit = repositories.kit(root)
    @implementation = repositories.implementation(root)
    @files = SourceArchiveFixtureFiles.new(@suite, @kit, @implementation)
    @files.write
    @cache = SourceArchiveFixtureCache.new(
      root, @files.implementation_url, @implementation.fetch(:remote)
    )
    @cache.prepare_implementation
  end

  def build
    options = AcceptanceKit::SourceArchiveOptions.new(
      root: @suite.fetch(:work), kit_root: @kit.fetch(:work),
      manifest: @files.manifest_path, evidence: @files.evidence_path,
      output: archive_path
    )
    AcceptanceKit::SourceArchive.new(
      options, repository_cache: @cache.cache
    ).call
  end

  def archive_path
    File.join(@suite.fetch(:work), "build/acceptance.red-source-archive.tar.gz")
  end

  def reject_credentials
    @files.reject_credentials
  end

  def seed(archive)
    @cache.seed(archive, self)
  end
end
