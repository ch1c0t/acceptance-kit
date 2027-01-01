# frozen_string_literal: true

require_relative "test_helper"
require "digest"
require "open3"
require "tmpdir"

# Verifies that archived descriptors cannot drift from proof metadata.
class ReproductionDescriptorIntegrityTest < Minitest::Test
  def test_rejects_a_descriptor_that_disagrees_with_metadata
    Dir.mktmpdir do |root|
      initialize_git(root)
      path = write_reproduction(root)
      metadata_path = path.sub(
        "acceptance.red-reproduce.rb", "acceptance.red-reproduction.json"
      )
      tamper_descriptor(path)
      refresh_script_digest(path, metadata_path)
      assert_metadata_rejects_drift(path, metadata_path)
    end
  end

  private

  def write_reproduction(root)
    AcceptanceKit::Reproducer.write(
      root, writer_options, "suite" => {
        "repository" => "ch1c0t/example.acceptance"
      }
    )
  end

  def tamper_descriptor(path)
    descriptor = AcceptanceKit::ReproductionDescriptor.parse_script(
      File.read(path)
    )
    descriptor["kit_sha"] = "d" * 40
    File.write(path, AcceptanceKit::ReproductionScript.render(descriptor))
  end

  def refresh_script_digest(path, metadata_path)
    metadata = JSON.parse(File.read(metadata_path))
    metadata["script_sha256"] = Digest::SHA256.file(path).hexdigest
    File.write(metadata_path, JSON.pretty_generate(metadata))
  end

  def assert_metadata_rejects_drift(path, metadata_path)
    error = assert_raises(AcceptanceKit::Error) do
      AcceptanceKit::ReproductionMetadata.new(
        metadata_path, reproduction_evidence, path
      ).call
    end
    assert_equal "reproduction descriptor kit_sha differs from metadata",
                 error.message
  end

  def reproduction_evidence
    {
      "suite" => suite_evidence,
      "run" => run_evidence,
      "change" => change_evidence
    }
  end

  def suite_evidence
    {
      "repository" => "ch1c0t/example.acceptance",
      "revision" => "c" * 40, "base_revision" => "b" * 40
    }
  end

  def run_evidence
    { "kit_revision" => "a" * 40, "ruby_version" => RUBY_VERSION }
  end

  def change_evidence
    {
      "id" => "PR-24",
      "url" => "https://github.com/ch1c0t/example.acceptance/pull/24"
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
end
