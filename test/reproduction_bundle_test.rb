# frozen_string_literal: true

require_relative "test_helper"
require "digest"
require "fileutils"
require "shellwords"
require "tmpdir"

# Tests validation and evidence comparison for downloaded RED proof bundles.
class ReproductionBundleTest < Minitest::Test
  def setup
    @directory = Dir.mktmpdir("red-proof-bundle-")
    write_bundle
  end

  def teardown
    FileUtils.rm_rf(@directory)
  end

  def test_validates_pins_and_selects_one_proof
    context = AcceptanceKit::ReproductionBundle.new(
      @directory, "signals.default-disposition"
    ).validate
    assert_equal 12, context.pull_request
    assert_equal ["signals.default-disposition"],
                 context.proofs.map { |proof| proof.fetch("id") }
  end

  def test_rejects_a_tampered_script
    File.open(script_path, "a") { |file| file.puts "echo changed" }
    error = assert_raises(AcceptanceKit::Error) { bundle.validate }
    assert_equal "reproduction script digest differs", error.message
  end

  def test_rejects_a_proof_not_in_the_evidence
    error = assert_raises(AcceptanceKit::Error) do
      AcceptanceKit::ReproductionBundle.new(
        @directory, "unknown.proof"
      ).validate
    end
    assert_includes error.message, "not present in RED evidence"
  end

  def test_replays_and_compares_evidence
    write_copy_script
    replay = AcceptanceKit::ReproductionBundle.new(
      @directory, "signals.default-disposition"
    )\n    output, = capture_io { assert_equal 0, replay.call }
    assert_includes output, "REPRODUCED: signals.default-disposition"
    workspace = output[/Replay workspace: (.+)/, 1]\n    filter = File.read(File.join(workspace, "proof-filter"))
    assert_equal "signals.default-disposition", filter
  end

  private

  def bundle
    AcceptanceKit::ReproductionBundle.new(@directory)
  end

  def evidence
    @evidence ||= JSON.parse(
      File.read(File.join(ROOT, "examples/red-evidence.json"))
    ).tap do |data|
      data.fetch("suite")["base_revision"] = "c" * 40
      data.fetch("change")["url"] =
        "https://github.com/ch1c0t/example-service.acceptance/pull/12"
      data.fetch("run")["kit_revision"] = "d" * 40
      data.fetch("run")["ruby_version"] = RUBY_VERSION
    end
  end

  def script_path
    File.join(@directory, "acceptance.red-reproduce.sh")
  end

  def metadata_path
    File.join(@directory, "acceptance.red-reproduction.json")
  end

  def write_bundle
    FileUtils.mkdir_p(File.join(@directory, "acceptance-proof-work"))
    File.write(File.join(@directory, "acceptance.red-evidence.json"),
               JSON.pretty_generate(evidence))
    File.write(File.join(@directory, "acceptance.red-report.md"), "# RED proof")
    File.write(
      File.join(@directory, "acceptance-proof-work/environment.txt"),
      "Ruby: ruby #{RUBY_VERSION} (test)\n"
    )
    File.write(
      File.join(@directory, "acceptance-proof-work/diagnostics.json"), "{}\n"
    )
    File.write(script_path, "#!/usr/bin/env bash\nexit 0\n")
    write_metadata
  end

  def write_metadata
    suite = evidence.fetch("suite")
    run = evidence.fetch("run")
    data = {
      "schema" => "acceptance.red.reproduction.v1",
      "suite_repository" => suite.fetch("repository"),
      "pull_request" => 12,
      "base_revision" => suite.fetch("base_revision"),
      "head_revision" => suite.fetch("revision"),
      "kit_revision" => run.fetch("kit_revision"),
      "git_object_format" => "sha1",
      "kit_git_object_format" => "sha1",
      "change_id" => evidence.fetch("change")["id"],
      "change_url" => evidence.fetch("change").fetch("url"),
      "ruby_version" => run.fetch("ruby_version"),
      "script_sha256" => Digest::SHA256.file(script_path).hexdigest
    }
    File.write(metadata_path, JSON.pretty_generate(data))
  end

  def write_copy_script
    path = Shellwords.escape(
      File.join(@directory, "acceptance.red-evidence.json")
    )
    source = <<~SH
      #!/usr/bin/env bash
      set -euo pipefail
      target="$ACCEPTANCE_REPRODUCE_DIR/acceptance-suite/build"
      mkdir -p "$target"
      cp #{path} "$target/acceptance.red-evidence.json"
      printf '%s' "$ACCEPTANCE_REPRODUCE_PROOF" \\
        > "$ACCEPTANCE_REPRODUCE_DIR/proof-filter"
    SH
    File.write(script_path, source)
    write_metadata
  end
end
