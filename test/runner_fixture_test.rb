# frozen_string_literal: true

require_relative "test_helper"
require "fileutils"
require "tmpdir"

# Tests creation and caching of pinned known-bad fixtures.
class RunnerFixtureTest < Minitest::Test
  def test_builds_and_caches_pinned_fixture
    Dir.mktmpdir { |dir| assert_cached_fixture(dir) }
  end

  def test_clones_sha256_known_bad_repositories
    Dir.mktmpdir do |dir|
      source = source_repo(dir, format: "sha256")
      target = target(source, commit(source))
      proof = { "id" => "fixture.sha256", "known_bad" => target }
      binary = AcceptanceKit::Fixture.new(
        File.join(dir, "work")
      ).build(proof)
      assert File.executable?(binary)
    end
  end

  def assert_cached_fixture(dir)
    source = source_repo(dir)
    proof = { "id" => "fixture.one",
              "known_bad" => target(source, commit(source)) }
    fixture = AcceptanceKit::Fixture.new(File.join(dir, "work"))
    binary = fixture.build(proof)
    assert File.executable?(binary)
    assert_equal binary, fixture.build(proof)
    log = File.join(dir, "work", "logs", "fixture.one.fixture.log")
    assert_includes File.read(log), "build 1"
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
    IO.popen(["git", "-C", source, "rev-parse", "HEAD"], &:read).strip
  end

  def target(source, revision)
    { "repository" => "owner/project",
      "clone_url" => "file://#{source}", "revision" => revision,
      "build" => [["mkdir", "-p", "out"], ["touch", "out/app"],
                  ["chmod", "+x", "out/app"]], "artifact" => "out/app" }
  end

  def git(*args)
    system("git", *args, exception: true, out: File::NULL)
  end
end
