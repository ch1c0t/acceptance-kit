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

# Tests the single, complete Acceptance Kit upgrade operation.
class UpgradeCoordinatorTest < Minitest::Test
  OLD_REVISION = "a" * 40
  NEW_REVISION = "b" * 64
  KIT_REPOSITORY = "ch1c0t/acceptance-kit"

  def setup
    @root = Dir.mktmpdir("upgrade-coordinator")
    @manifest = File.join(@root, ".acceptance-kit.yml")
    source = File.read(File.join(ROOT, "examples/proof-manifest.yml"))
    File.write(@manifest, source)
    setup_workflow
    initialize_repository
    @kit_resolver = FixedCoordinatorKitResolver.new(NEW_REVISION)
  end

  def setup_workflow
    directory = File.join(@root, ".github/workflows")
    FileUtils.mkdir_p(directory)
    @workflow = File.join(directory, "ci.yml")
    File.write(@workflow, <<~YAML)
      jobs:
        red:
          uses: #{KIT_REPOSITORY}/.github/workflows/red-proof.yml@#{OLD_REVISION}
        publisher:
          uses: #{KIT_REPOSITORY}/.github/workflows/publish-red-proof.yml@#{OLD_REVISION}
          with:
            fallback-kit-ref: #{OLD_REVISION}
        local:
          uses: ./.github/workflows/local.yml
        external:
          uses: example/other/.github/workflows/build.yml@v2
        validate:
          steps:
            - uses: actions/checkout@v4
            - uses: ruby/setup-ruby@v1
    YAML
  end

  def initialize_repository
    command("git", "init", "--quiet", @root)
    command("git", "-C", @root, "add", ".")
    command("git", "-C", @root, "-c", "user.name=Test",
            "-c", "user.email=test@example.com", "commit", "-m", "fixture")
  end

  def teardown
    FileUtils.remove_entry(@root)
  end

  def test_updates_manifest_workflows_fallback_and_actions_together
    capture_io { coordinator.call }

    manifest = File.read(@manifest)
    workflow = File.read(@workflow)
    assert_includes manifest, "revision: #{NEW_REVISION}"
    assert_includes workflow, "red-proof.yml@#{NEW_REVISION}"
    assert_includes workflow, "publish-red-proof.yml@#{NEW_REVISION}"
    assert_includes workflow, "fallback-kit-ref: #{NEW_REVISION}"
    assert_includes workflow, "uses: ./.github/workflows/local.yml"
    assert_includes workflow,
                    "uses: example/other/.github/workflows/build.yml@v2"
    assert_includes workflow, "actions/checkout@#{'c' * 40}"
    assert_includes workflow, "ruby/setup-ruby@#{'c' * 40}"
    assert_equal [
      ["https://github.com/#{KIT_REPOSITORY}.git", "main"]
    ], @kit_resolver.calls
  end

  def test_reports_no_updates_when_all_references_are_current
    coordinator.call
    command("git", "-C", @root, "add", ".")
    command("git", "-C", @root, "-c", "user.name=Test",
            "-c", "user.email=test@example.com", "commit", "-m", "upgrade")
    output, = capture_io { coordinator.call }

    assert_includes output, "No updates available."
    assert_equal 2, @kit_resolver.calls.size
  end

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

  private

  def coordinator
    options = AcceptanceKit::UpgradeCoordinator::Options.new(
      target: "main", root: @root,
      kit_resolver: @kit_resolver,
      action_resolver: FixedCoordinatorActionResolver.new
    )
    AcceptanceKit::UpgradeCoordinator.new(options)
  end

  def command(*args)
    output, error, status = Open3.capture3(*args)
    raise error unless status.success?

    output.strip
  end
end
