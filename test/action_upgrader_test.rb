# frozen_string_literal: true

require_relative "test_helper"
require "fileutils"
require "tmpdir"

# Shared temporary repository and workflow fixtures for Action upgrader tests.
module ActionUpgraderTestSupport
  SHA = "a" * 40
  KIT_WORKFLOW_SOURCE = <<~'YAML'.freeze
    jobs:
      red:
        uses: __REPOSITORY__/.github/workflows/red-proof.yml@__SHA__
      publisher:
        uses: __REPOSITORY__/.github/workflows/publish-red-proof.yml@__SHA__
        with:
          fallback-kit-ref: __SHA__
      local:
        uses: ./.github/workflows/local.yml
      other:
        uses: example/other/.github/workflows/ci.yml@v1
  YAML

  EXPECTED_CALLS = [
    ["actions/checkout", 4],
    ["ruby/setup-ruby", 3],
    ["org/example", 2],
    ["actions/cache", 4]
  ].freeze

  def setup
    @root = Dir.mktmpdir("action-upgrader")
    @directory = File.join(@root, ".github/workflows")
    FileUtils.mkdir_p(@directory)
    @path = File.join(@directory, "ci.yml")
    @resolver = FixedActionRevisionResolver.new
    @upgrader = AcceptanceKit::ActionUpgrader.new(
      root: @root, resolver: @resolver,
      kit_repository: "ch1c0t/acceptance-kit", kit_revision: "d" * 40
    )
  end

  def teardown
    FileUtils.remove_entry(@root)
  end

  private

  def prepare(source)
    write_source(source)
    @upgrader.prepare.fetch(0)
  end

  def write_source(source)
    File.write(@path, source)
  end

  def assert_upgrade_error(source, message)
    error = assert_raises(AcceptanceKit::Error) { prepare(source) }
    assert_includes error.message, message
  end

  def source_with(reference)
    "jobs:\n  test:\n    steps:\n      - uses: #{reference}\n"
  end

  def skipped_workflow_source
    <<~YAML
      jobs:
        test:
          steps:
            - uses: ./local
            - uses: docker://example/image
            - uses: ${{ matrix.action }}
    YAML
  end

  def workflow_source
    <<~YAML
      jobs:
        test:
          steps:
            - uses: actions/checkout@v4 # v4.1.0; keep
            - uses: "ruby/setup-ruby@v3" # keep
            - uses: 'org/example/action@v2' # v2.1.0
            - uses: actions/cache@#{SHA} # v4.2.0
    YAML
  end
end

# Supplies deterministic Action releases to workflow-upgrader tests.
class FixedActionRevisionResolver
  REVISION = "c" * 40

  attr_reader :calls

  def initialize
    @calls = []
  end

  def resolve(repository, major)
    @calls << [repository, major]
    AcceptanceKit::ActionRelease.new(
      version: "#{major}.9.9",
      revision: REVISION
    )
  end
end

# Covers source-preserving Action workflow preparation.
class ActionUpgraderTest < Minitest::Test
  include ActionUpgraderTestSupport

  def test_rewrites_refs_and_preserves_quotes_and_comments
    change = prepare(workflow_source)
    sha = FixedActionRevisionResolver::REVISION
    assert_includes change.updated, "actions/checkout@#{sha} # 4.9.9; keep"
    assert_includes change.updated, %("ruby/setup-ruby@#{sha}" # 3.9.9; keep)
    assert_includes change.updated, %('org/example/action@#{sha}' # 2.9.9)
    assert_equal EXPECTED_CALLS, @resolver.calls
  end

  def test_rewrites_kit_workflows_and_publisher_fallback
    change = prepare(kit_workflow_source)
    assert_kit_workflow_pins(change.updated)
    assert_preserved_workflow_references(change.updated)
    assert_empty @resolver.calls
  end

  def kit_workflow_source
    KIT_WORKFLOW_SOURCE.gsub("__REPOSITORY__", "ch1c0t/acceptance-kit")
                       .gsub("__SHA__", SHA)
  end

  def assert_kit_workflow_pins(updated)
    revision = "d" * 40
    assert_includes updated, "red-proof.yml@#{revision}"
    assert_includes updated, "publish-red-proof.yml@#{revision}"
    assert_includes updated, "fallback-kit-ref: #{revision}"
  end

  def assert_preserved_workflow_references(updated)
    assert_includes updated, "uses: ./.github/workflows/local.yml"
    assert_includes updated, "uses: example/other/.github/workflows/ci.yml@v1"
  end

  def test_rejects_invalid_publisher_fallback
    source = <<~YAML
      jobs:
        publisher:
          uses: ch1c0t/acceptance-kit/.github/workflows/publish-red-proof.yml@main
          with:
            fallback-kit-ref: main
    YAML
    assert_upgrade_error(source, "fallback-kit-ref")
  end

  def test_skips_local_docker_and_expression_references
    write_source(skipped_workflow_source)
    assert_empty @upgrader.prepare
    assert_empty @resolver.calls
  end
end

# Covers invalid, ambiguous, and unsafe workflow inputs.
class ActionUpgraderValidationTest < Minitest::Test
  include ActionUpgraderTestSupport

  def test_requires_a_version_comment_for_existing_sha_pins
    assert_upgrade_error(
      source_with("actions/checkout@#{SHA}"), "cannot infer Action major"
    )
  end

  def test_rejects_refs_without_a_supported_major
    assert_upgrade_error(
      source_with("actions/checkout@main"), "cannot infer Action major"
    )
  end

  def test_rejects_duplicate_uses_fields
    source = <<~YAML
      jobs:
        test:
          steps:
            - uses: actions/checkout@v4
              uses: actions/cache@v4
    YAML
    assert_upgrade_error(source, "duplicate workflow field: uses")
  end

  def test_rejects_multiple_references_on_one_line
    source = "jobs: {test: {steps: [{uses: actions/checkout@v4}, {uses: actions/cache@v4}]}}\n"
    assert_upgrade_error(source, "multiple action references on one YAML line")
  end

  def test_refuses_symlinks
    File.write(File.join(@root, "target.yml"), workflow_source)
    File.symlink(File.join(@root, "target.yml"), @path)
    error = assert_raises(AcceptanceKit::Error) { @upgrader.prepare }
    assert_includes error.message, "workflow must not be a symlink"
  end

  def test_rejects_invalid_utf8_and_yaml
    File.binwrite(@path, "\xFF".b)
    error = assert_raises(AcceptanceKit::Error) { @upgrader.prepare }
    assert_includes error.message, "not valid UTF-8"
    assert_upgrade_error("jobs:\n  test: [\n", "invalid workflow YAML")
  end
end
