# frozen_string_literal: true

require_relative "test_helper"
require "digest"
require "open3"
require "tmpdir"

# Tests generated Ruby scripts and their immutable reproduction metadata.
class RunnerReproducerTest < Minitest::Test
  def test_renders_a_standalone_ruby_script_with_shared_cache
    script = reproduction_script
    assert_includes script, "#!/usr/bin/env ruby"
    assert_includes script, "class ReproductionRunner"
    assert_includes script, "class ReproductionSourceArchive"
    assert_includes script, "SOURCE_ARCHIVE_SHA256 = nil"
    assert_includes script, "RepositoryCache.new"
    assert_includes script, "file.flock"
    assert_includes script, "Open3.popen2e(environment, *command)"
    refute_includes script, "command -v flock"
    refute_includes script, "cache_checkout"
    refute_includes script, "set -Eeuo"
    assert_valid_ruby(script)
  end

  def test_writes_metadata_with_script_digest
    metadata, digest, path = write_metadata
    assert_equal "acceptance.red-reproduce.rb", File.basename(path)
    assert_equal "sha1", metadata.fetch("git_object_format")
    assert_equal "PR-24", metadata.fetch("change_id")
    assert_equal digest, metadata.fetch("script_sha256")
    assert_nil metadata["source_archive_sha256"]
  end

  private

  def write_metadata
    Dir.mktmpdir do |root|
      initialize_git(root)
      path = AcceptanceKit::Reproducer.write(
        root, writer_options, "suite" => {
          "repository" => "ch1c0t/example.acceptance"
        }
      )
      [JSON.parse(File.read(metadata_path(path))),
       Digest::SHA256.file(path).hexdigest, path]
    end
  end

  def reproduction_script
    AcceptanceKit::Reproducer.render(reproduction_input)
  end

  def reproduction_input
    AcceptanceKit::Reproducer::Inputs.new(
      suite: "ch1c0t/example.acceptance", number: 24,
      base: "b" * 64, head: "c" * 64, kit: "a" * 64,
      manifest: ".acceptance-kit.yml", format: "sha256",
      change_id: "PR-24",
      change_url: "https://github.com/ch1c0t/example.acceptance/pull/24"
    )
  end

  def writer_options
    Struct.new(
      :change_url, :change_id, :kit_revision, :base, :head, :manifest
    ).new(
      "https://github.com/ch1c0t/example.acceptance/pull/24", "PR-24",
      "a" * 40, "b" * 40, "c" * 40, ".acceptance-kit.yml"
    )
  end

  def initialize_git(root)
    _, error, status = Open3.capture3("git", "-C", root, "init", "--quiet")
    assert status.success?, error
  end

  def metadata_path(path)
    path.sub(/acceptance\.red-reproduce\.rb\z/,
             "acceptance.red-reproduction.json")
  end

  def assert_valid_ruby(source)
    _, error, status = Open3.capture3("ruby", "-c", stdin_data: source)
    assert status.success?, error
  end
end
