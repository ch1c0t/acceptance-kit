# frozen_string_literal: true

require_relative "test_helper"
require_relative "support/source_archive_fixture"
require_relative "../lib/acceptance_kit/runner/reproducer/script/source_cache"
require_relative "../lib/acceptance_kit/runner/reproducer/script/archive"
require "digest"
require "tmpdir"

# Tests creation and offline restoration of pinned Git source archives.
class SourceArchiveTest < Minitest::Test
  def test_archives_pinned_repositories_and_seeds_the_replay_cache
    Dir.mktmpdir("source-archive-") do |directory|
      fixture = SourceArchiveTestFixture.new(directory)
      archive = assert_deterministic_archive(fixture)
      assert_archive_metadata(archive)
      fixture.seed(archive)
    end
  end

  def test_rejects_source_urls_with_credentials
    Dir.mktmpdir("source-archive-") do |directory|
      fixture = SourceArchiveTestFixture.new(directory)
      fixture.reject_credentials
      error = assert_raises(AcceptanceKit::Error) { fixture.build }
      assert_includes error.message, "credentials or parameters"
    end
  end

  private

  def assert_deterministic_archive(fixture)
    first = fixture.build
    digest = Digest::SHA256.file(first).hexdigest
    second = fixture.build
    assert_equal digest, Digest::SHA256.file(second).hexdigest
    second
  end

  def assert_archive_metadata(archive)
    directory = File.dirname(archive)
    metadata = JSON.parse(File.read(
      File.join(directory, "acceptance.red-reproduction.json")
    ))
    script = File.join(directory, "acceptance.red-reproduce.rb")
    assert_equal Digest::SHA256.file(archive).hexdigest,
                 metadata.fetch("source_archive_sha256")
    assert_equal Digest::SHA256.file(script).hexdigest,
                 metadata.fetch("script_sha256")
  end
end
