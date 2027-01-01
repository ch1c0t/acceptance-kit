# frozen_string_literal: true

require_relative "test_helper"
require "digest"
require "open3"
require "tmpdir"

# Tests reproducibility scripts pin the expected inputs and reject head drift.
class RunnerReproducerTest < Minitest::Test
  def test_pins_reproduction_inputs_and_rejects_head_drift
    script = reproduction_script
    assert_revision_pins(script)
    assert_head_guard(script)
    assert_cache_checkout(script)
    assert_proof_filter(script)
    assert_valid_shell(script)
  end

  def test_writes_metadata_with_script_digest
    metadata, digest = write_metadata
    assert_metadata(metadata, digest)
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
       Digest::SHA256.file(path).hexdigest]
    end
  end

  def assert_metadata(metadata, digest)
    assert_equal "sha1", metadata.fetch("git_object_format")
    assert_equal "PR-24", metadata.fetch("change_id")
    assert_equal digest, metadata.fetch("script_sha256")
  end

  def reproduction_script
    input = AcceptanceKit::Reproducer::Inputs.new(
      suite: "ch1c0t/example.acceptance", number: 24,
      base: "b" * 64, head: "c" * 64, kit: "a" * 64,
      manifest: ".acceptance-kit.yml", format: "sha256",
      change_id: "PR-24",
      change_url: "https://github.com/ch1c0t/example.acceptance/pull/24"
    )
    AcceptanceKit::Reproducer.render(input)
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
    path.sub(/acceptance\.red-reproduce\.sh\z/,
             "acceptance.red-reproduction.json")
  end

  def assert_revision_pins(script)
    assert_includes script, "refs/pull/$PULL_REQUEST_NUMBER/head"
    assert_includes script, "EXPECTED_RUBY=#{RUBY_VERSION}"
    assert_includes script, "KIT_SHA=#{"a" * 64}"
    assert_includes script, "KIT_GIT_OBJECT_FORMAT=sha256"
    assert_includes script, "GIT_OBJECT_FORMAT=sha256"
    assert_includes script, "SUITE_REPOSITORY=ch1c0t/example.acceptance"
    assert_includes script, "ACCEPTANCE_CHANGE_URL=$CHANGE_URL"
  end

  def assert_head_guard(script)
    assert_includes script, "PR head changed: expected $expected"
    assert_includes script, "test \"$actual_head\" = \"$HEAD_SHA\""
    assert_includes script, "tee \"$WORK_DIR/reproduction.log\""
  end

  def assert_cache_checkout(script)
    assert_includes script, "git init --bare --object-format"
    assert_includes script, "flock -x 9"
    assert_includes script, "cache_checkout kit ch1c0t acceptance-kit"
    assert_includes script, "cache_checkout suites \"$SUITE_OWNER\""
    assert_includes script, "worktree add --detach \"$worktree\" \"$revision\""
    assert_includes script, "refs/acceptance-kit/pull-requests"
    refute_includes script, "git clone"
  end

  def assert_proof_filter(script)
    assert_includes script, "PROOF_ARGS+=(--proof \"$ACCEPTANCE_REPRODUCE_PROOF\")"
    assert_includes script, "PROOF_ARGS[@]"
  end

  def assert_valid_shell(script)
    _, error, status = Open3.capture3("bash", "-n", stdin_data: script)
    assert status.success?, error
  end
end
