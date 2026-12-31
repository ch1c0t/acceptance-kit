# frozen_string_literal: true

require_relative "test_helper"
require "open3"
require "fileutils"
require "tmpdir"

# Resolves a fixed Kit revision and records the requested target.
class FixedCoordinatorKitResolver
  attr_reader :calls

  def initialize(revision)
    @revision = revision
    @calls = []
  end

  def resolve(url, target)
    @calls << [url, target]
    @revision
  end
end

# Resolves deterministic third-party Action releases for upgrade tests.
class FixedCoordinatorActionResolver
  def resolve(_repository, major)
    AcceptanceKit::ActionRelease.new(
      version: "#{major}.9.9", revision: "c" * 40
    )
  end
end

# Shared fixtures and assertions for complete Kit-upgrade tests.
module UpgradeCoordinatorTestSupport
  OLD_REVISION = "a" * 40
  NEW_REVISION = "b" * 64
  KIT_REPOSITORY = "ch1c0t/acceptance-kit"
  WORKFLOW = <<~YAML.freeze
    jobs:
      red:
        uses: #{KIT_REPOSITORY}/.github/workflows/red-proof.yml@OLD
      publisher:
        uses: #{KIT_REPOSITORY}/.github/workflows/publish-red-proof.yml@OLD
        with:
          fallback-kit-ref: OLD
      local:
        uses: ./.github/workflows/local.yml
      external:
        uses: example/other/.github/workflows/build.yml@v2
      validate:
        steps:
          - uses: actions/checkout@v4
          - uses: ruby/setup-ruby@v1
  YAML

  def setup_workflow(root)
    directory = File.join(root, ".github/workflows")
    FileUtils.mkdir_p(directory)
    @workflow = File.join(directory, "ci.yml")
    source = WORKFLOW.gsub("OLD", OLD_REVISION)
    File.write(@workflow, source)
  end

  def initialize_repository(root)
    command("git", "init", "--quiet", root)
    command("git", "-C", root, "add", ".")
    command("git", "-C", root, "-c", "user.name=Test",
            "-c", "user.email=test@example.com", "commit", "-m", "fixture")
  end

  def commit_upgrade(root)
    command("git", "-C", root, "add", ".")
    command("git", "-C", root, "-c", "user.name=Test",
            "-c", "user.email=test@example.com", "commit", "-m", "upgrade")
  end

  def command(*args)
    output, error, status = Open3.capture3(*args)
    raise error unless status.success?

    output.strip
  end

  def assert_upgraded_files
    assert_manifest_revision
    workflow = File.read(@workflow)
    assert_kit_workflow_pins(workflow)
    assert_preserved_workflow_references(workflow)
    assert_third_party_action_pins(workflow)
  end

  def assert_manifest_revision
    manifest = File.read(@manifest)
    assert_includes manifest, "revision: #{NEW_REVISION}"
  end

  def assert_kit_workflow_pins(workflow)
    assert_includes workflow, "red-proof.yml@#{NEW_REVISION}"
    assert_includes workflow, "publish-red-proof.yml@#{NEW_REVISION}"
    assert_includes workflow, "fallback-kit-ref: #{NEW_REVISION}"
  end

  def assert_preserved_workflow_references(workflow)
    assert_includes workflow, "uses: ./.github/workflows/local.yml"
    assert_includes workflow,
                    "uses: example/other/.github/workflows/build.yml@v2"
  end

  def assert_third_party_action_pins(workflow)
    revision = "c" * 40
    assert_includes workflow, "actions/checkout@#{revision}"
    assert_includes workflow, "ruby/setup-ruby@#{revision}"
  end
end

# Tests the single, complete Acceptance Kit upgrade operation.
class UpgradeCoordinatorTest < Minitest::Test
  include UpgradeCoordinatorTestSupport

  def setup
    @root = Dir.mktmpdir("upgrade-coordinator")
    @manifest = File.join(@root, ".acceptance-kit.yml")
    source = File.read(File.join(ROOT, "examples/proof-manifest.yml"))
    File.write(@manifest, source)
    setup_workflow(@root)
    initialize_repository(@root)
    @kit_resolver = FixedCoordinatorKitResolver.new(NEW_REVISION)
  end

  def teardown
    FileUtils.remove_entry(@root)
  end

  def test_updates_all_kit_references_and_third_party_actions
    capture_io { coordinator.call }
    assert_upgraded_files
    assert_equal expected_resolution, @kit_resolver.calls
  end

  def test_reports_no_updates_when_all_references_are_current
    coordinator.call
    commit_upgrade(@root)
    output, = capture_io { coordinator.call }

    assert_includes output, "No updates available."
    assert_equal 2, @kit_resolver.calls.size
  end

  private

  def coordinator
    options = AcceptanceKit::UpgradeCoordinator::Options.new(
      target: "main", root: @root,
      kit_resolver: @kit_resolver,
      action_resolver: FixedCoordinatorActionResolver.new
    )
    AcceptanceKit::UpgradeCoordinator.new(options)
  end

  def expected_resolution
    [["https://github.com/#{KIT_REPOSITORY}.git", "main"]]
  end
end

# Tests command-line validation for the unified upgrade command.
class UpgradeCommandTest < Minitest::Test
  def test_requires_an_explicit_target
    _output, error = capture_io do
      assert_equal 1, AcceptanceKit::CLI.call(["upgrade"])
    end
    assert_includes error, "missing --to REF"
  end

  def test_rejects_removed_scope_flags
    ["--only-kit", "--only-actions"].each do |flag|
      _output, error = capture_io do
        assert_equal 1, AcceptanceKit::CLI.call(
          ["upgrade", "--to", "main", flag]
        )
      end
      assert_includes error, "invalid option: #{flag}"
    end
  end

  def test_rejects_unexpected_arguments
    _output, error = capture_io do
      assert_equal 1, AcceptanceKit::CLI.call(
        ["upgrade", "--to", "main", "extra"]
      )
    end
    assert_includes error, "unexpected arguments"
  end
end
