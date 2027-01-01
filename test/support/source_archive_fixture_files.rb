# frozen_string_literal: true

require "fileutils"
require "json"
require "yaml"

# Writes the manifest and evidence for a source archive test fixture.
class SourceArchiveFixtureFiles
  def initialize(suite, kit, implementation)
    @suite = suite
    @kit = kit
    @implementation = implementation
    @suite_repository = "ch1c0t/example-suite.acceptance"
    @implementation_repository = "ch1c0t/example-project"
    @implementation_url = "https://github.com/#{@implementation_repository}.git"
  end

  attr_reader :suite_repository, :implementation_repository,
              :implementation_url, :manifest, :manifest_path, :evidence,
              :evidence_path

  def write
    write_manifest
    write_evidence
    write_reproducer
  end

  def reject_credentials
    target = @manifest.fetch("proofs").first.fetch("known_bad")
    target["clone_url"] = "https://token@github.com/ch1c0t/example-project.git"
    save_manifest
  end

  private

  def write_manifest
    @manifest = YAML.safe_load_file(
      File.join(ROOT, "examples/proof-manifest.yml"), aliases: false
    )
    @manifest["suite"]["repository"] = @suite_repository
    @manifest["acceptance_kit"]["revision"] = @kit.fetch(:revision)
    target = @manifest.fetch("proofs").first.fetch("known_bad")
    target["repository"] = @implementation_repository
    target["revision"] = @implementation.fetch(:head)
    target["clone_url"] = @implementation_url
    @manifest_path = File.join(@suite.fetch(:work), ".acceptance-kit.yml")
    save_manifest
  end

  def save_manifest
    File.write(@manifest_path, YAML.dump(@manifest))
  end

  def write_evidence
    @evidence = example_evidence
    @evidence_path = File.join(
      @suite.fetch(:work), "build/acceptance.red-evidence.json"
    )
    FileUtils.mkdir_p(File.dirname(@evidence_path))
    File.write(@evidence_path, JSON.pretty_generate(@evidence))
  end

  def example_evidence
    data = JSON.parse(File.read(File.join(ROOT, "examples/red-evidence.json")))
    pin_suite(data)
    pin_implementation(data)
    data
  end

  def pin_suite(data)
    suite = data.fetch("suite")
    suite["repository"] = @suite_repository
    suite["revision"] = @suite.fetch(:head)
    suite["base_revision"] = @suite.fetch(:base)
    change = data.fetch("change")
    change["repository"] = @suite_repository
    change["revision"] = @suite.fetch(:head)
    change["url"] = "https://github.com/#{@suite_repository}/pull/24"
  end

  def pin_implementation(data)
    run = data.fetch("run")
    run["kit_revision"] = @kit.fetch(:revision)
    run["ruby_version"] = RUBY_VERSION
    target = data.fetch("proofs").first.fetch("known_bad")
    target["repository"] = @implementation_repository
    target["revision"] = @implementation.fetch(:head)
  end

  def write_reproducer
    options = Struct.new(
      :change_url, :change_id, :kit_revision, :base, :head, :manifest
    ).new(
      @evidence.dig("change", "url"), @evidence.dig("change", "id"),
      @kit.fetch(:revision), @suite.fetch(:base), @suite.fetch(:head),
      ".acceptance-kit.yml"
    )
    AcceptanceKit::Reproducer.write(@suite.fetch(:work), options, @manifest)
  end
end
