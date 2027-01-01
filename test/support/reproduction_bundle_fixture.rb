# frozen_string_literal: true

require "digest"
require "fileutils"
require "json"
require "shellwords"
require "tmpdir"

# Builds small RED artifact directories for reproduction tests.
class ReproductionBundleFixture
  attr_reader :directory

  def initialize(root)
    @directory = Dir.mktmpdir("red-proof-bundle-", root)
    @script_name = "acceptance.red-reproduce.rb"
    write_bundle
  end

  def remove
    FileUtils.rm_rf(@directory)
  end

  def evidence
    @evidence ||= sample_evidence
  end

  def script_path
    File.join(@directory, @script_name)
  end

  def write_copy_script
    File.write(script_path, ruby_copy_script)
    write_metadata
  end

  def write_legacy_shell_script
    FileUtils.rm_f(script_path)
    @script_name = "acceptance.red-reproduce.sh"
    File.write(script_path, shell_copy_script)
    write_metadata
  end

  private

  def sample_evidence
    data = JSON.parse(File.read(File.join(ROOT, "examples/red-evidence.json")))
    data.fetch("suite")["base_revision"] = "c" * 40
    data.fetch("change")["url"] = change_url
    data.fetch("run")["kit_revision"] = "d" * 40
    data.fetch("run")["ruby_version"] = RUBY_VERSION
    data
  end

  def change_url
    "https://github.com/ch1c0t/example-service.acceptance/pull/12"
  end

  def write_bundle
    FileUtils.mkdir_p(File.join(@directory, "acceptance-proof-work"))
    write_evidence
    write_report
    write_environment
    write_diagnostics
    File.write(script_path, "#!/usr/bin/env ruby\nexit 0\n")
    write_metadata
  end

  def write_evidence
    path = File.join(@directory, "acceptance.red-evidence.json")
    File.write(path, JSON.pretty_generate(evidence))
  end

  def write_report
    path = File.join(@directory, "acceptance.red-report.md")
    File.write(path, "# RED proof")
  end

  def write_environment
    path = File.join(@directory, "acceptance-proof-work/environment.txt")
    File.write(path, "Ruby: ruby #{RUBY_VERSION} (test)\n")
  end

  def write_diagnostics
    path = File.join(@directory, "acceptance-proof-work/diagnostics.json")
    File.write(path, "{}\n")
  end

  def write_metadata
    data = metadata_pins.merge(metadata_change)
    data["script_sha256"] = Digest::SHA256.file(script_path).hexdigest
    path = File.join(@directory, "acceptance.red-reproduction.json")
    File.write(path, JSON.pretty_generate(data))
  end

  def metadata_pins
    suite_metadata.merge(run_metadata).merge(
      "schema" => "acceptance.red.reproduction.v1",
      "pull_request" => 12,
      "git_object_format" => "sha1",
      "kit_git_object_format" => "sha1"
    )
  end

  def suite_metadata
    suite = evidence.fetch("suite")
    {
      "suite_repository" => suite.fetch("repository"),
      "base_revision" => suite.fetch("base_revision"),
      "head_revision" => suite.fetch("revision")
    }
  end

  def run_metadata
    run = evidence.fetch("run")
    { "kit_revision" => run.fetch("kit_revision"),
      "ruby_version" => run.fetch("ruby_version") }
  end

  def metadata_change
    change = evidence.fetch("change")
    { "change_id" => change["id"], "change_url" => change.fetch("url") }
  end

  def ruby_copy_script
    source = File.join(@directory, "acceptance.red-evidence.json")
    <<~RUBY
      #!/usr/bin/env ruby
      require "fileutils"
      root = ENV.fetch("ACCEPTANCE_REPRODUCE_DIR")
      target = File.join(root, "acceptance-suite", "build")
      FileUtils.mkdir_p(target)
      FileUtils.cp(#{source.inspect},
                   File.join(target, "acceptance.red-evidence.json"))
      File.write(File.join(root, "proof-filter"),
                 ENV.fetch("ACCEPTANCE_REPRODUCE_PROOF", ""))
    RUBY
  end

  def shell_copy_script
    source = Shellwords.escape(
      File.join(@directory, "acceptance.red-evidence.json")
    )
    <<~SH
      #!/usr/bin/env bash
      set -euo pipefail
      target="$ACCEPTANCE_REPRODUCE_DIR/acceptance-suite/build"
      mkdir -p "$target"
      cp #{source} "$target/acceptance.red-evidence.json"
      printf '%s' "$ACCEPTANCE_REPRODUCE_PROOF" \
        > "$ACCEPTANCE_REPRODUCE_DIR/proof-filter"
    SH
  end
end
