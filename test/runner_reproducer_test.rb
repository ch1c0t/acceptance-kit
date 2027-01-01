# frozen_string_literal: true

require_relative "test_helper"
require "digest"
require "open3"
require "tmpdir"

# Tests compact launchers and their immutable reproduction metadata.
class RunnerReproducerTest < Minitest::Test
  def test_renders_a_compact_gem_backed_launcher
    script = reproduction_script
    assert_includes script, "#!/usr/bin/env ruby"
    assert_includes script, 'require "acceptance_kit"'
    assert_includes script, "AcceptanceKit::Reproducer.replay"
    refute_includes script, "class ReproductionRunner"
    refute_includes script, "RepositoryCache.new"
    refute_includes script, "file.flock"
    assert_operator script.bytesize, :<, 1_500

    descriptor = AcceptanceKit::ReproductionDescriptor.parse_script(script)
    assert_equal "sha256", descriptor.fetch("git_object_format")
    assert_equal "a" * 64, descriptor.fetch("kit_sha")
    assert_equal 1, descriptor.fetch("protocol")
    assert_no_pull_request_ref(script)
    assert_valid_ruby(script)
  end

  def test_rejects_an_unsupported_replay_protocol
    descriptor = AcceptanceKit::ReproductionDescriptor.build(reproduction_input)
    descriptor["protocol"] = 99

    error = assert_raises(AcceptanceKit::Error) do
      AcceptanceKit::ReproductionDescriptor.validate(descriptor)
    end
    assert_equal "unsupported reproduction protocol", error.message
  end

  def test_writes_metadata_with_script_digest
    metadata, digest, path = write_metadata
    assert_equal "acceptance.red-reproduce.rb", File.basename(path)
    assert_equal "sha1", metadata.fetch("git_object_format")
    assert_equal "PR-24", metadata.fetch("change_id")
    assert_equal digest, metadata.fetch("script_sha256")
    assert_equal 1, metadata.fetch("replay_protocol")
    assert_equal "file", metadata.fetch("manifest_path")
    assert_equal "https://github.com/ch1c0t/example.acceptance.git",
                 metadata.fetch("suite_url")
  end

  def assert_no_pull_request_ref(script)
    refute_includes script, "refs/pull/"
  end

  def test_rejects_a_descriptor_that_disagrees_with_metadata
    Dir.mktmpdir do |root|
      initialize_git(root)
      path = AcceptanceKit::Reproducer.write(
        root, writer_options, "suite" => {
          "repository" => "ch1c0t/example.acceptance"
        }
      )
      metadata_path = metadata_path(path)
      descriptor = AcceptanceKit::ReproductionDescriptor.parse_script(
        File.read(path)
      )
      descriptor["kit_sha"] = "d" * 40
      File.write(path, AcceptanceKit::ReproductionScript.render(descriptor))
      metadata = JSON.parse(File.read(metadata_path))
      metadata["script_sha256"] = Digest::SHA256.file(path).hexdigest
      File.write(metadata_path, JSON.pretty_generate(metadata))

      error = assert_raises(AcceptanceKit::Error) do
        AcceptanceKit::ReproductionMetadata.new(
          metadata_path, reproduction_evidence, path
        ).call
      end
      assert_equal "reproduction descriptor kit_sha differs from metadata",
                   error.message
    end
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


  def reproduction_evidence
    {
      "suite" => {
        "repository" => "ch1c0t/example.acceptance",
        "revision" => "c" * 40, "base_revision" => "b" * 40
      },
      "run" => { "kit_revision" => "a" * 40, "ruby_version" => RUBY_VERSION },
      "change" => {
        "id" => "PR-24",
        "url" => "https://github.com/ch1c0t/example.acceptance/pull/24"
      }
    }
  end

  def writer_options
    Struct.new(
      :change_url, :change_id, :kit_revision, :base, :head, :manifest
    ).new(
      "https://github.com/ch1c0t/example.acceptance/pull/24", "PR-24",
      "a" * 40, "b" * 40, "c" * 40, "file"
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
