# frozen_string_literal: true

require_relative "test_helper"
require "open3"
require "fileutils"
require "tmpdir"

# A test resolver that returns a predetermined Acceptance Kit revision.
class FixedKitResolver
  def initialize(revision)
    @revision = revision
  end

  def resolve(_url, _target)
    @revision
  end
end

# A test resolver that returns a predetermined GitHub Action revision.
class FixedActionResolver
  def resolve(_repository, major)
    AcceptanceKit::ActionRelease.new(
      version: "#{major}.9.9", revision: "c" * 40
    )
  end
end

# Tests upgrade modes and their effects on manifests and workflows.
class UpgradeModesTest < Minitest::Test
  def setup
    @root = Dir.mktmpdir("upgrade-modes")
    @manifest = File.join(@root, ".acceptance-kit.yml")
    source = File.read(File.join(ROOT, "examples/proof-manifest.yml"))
    File.write(@manifest, source)
    setup_workflow
    initialize_repository
    @current = AcceptanceKit::Manifest.load(@manifest)
                                      .dig("acceptance_kit", "revision")
  end

  def setup_workflow
    workflow_dir = File.join(@root, ".github/workflows")
    FileUtils.mkdir_p(workflow_dir)
    @workflow = File.join(workflow_dir, "ci.yml")
    File.write(@workflow, <<~YAML)
      jobs:
        test:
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

  def test_default_upgrades_kit_and_actions
    coordinator.call
    assert_includes File.read(@manifest), "revision: #{"b" * 64}"
    workflow = File.read(@workflow)
    assert_includes workflow, "actions/checkout@#{"c" * 40}"
    assert_includes workflow, "# 4.9.9"
    assert_includes workflow, "ruby/setup-ruby@#{"c" * 40}"
  end

  def test_only_kit_leaves_workflows_unchanged
    before = File.read(@workflow)
    coordinator(mode: :kit).call
    assert_equal before, File.read(@workflow)
  end

  def test_only_actions_leaves_manifest_unchanged
    before = File.read(@manifest)
    coordinator(mode: :actions).call
    assert_equal before, File.read(@manifest)
  end

  def test_rejects_both_only_flags
    _output, error = capture_io do
      assert_equal 1, AcceptanceKit::CLI.call([
                                                "upgrade", "--to", "main",
                                                "--only-kit", "--only-actions"
                                              ])
    end
    assert_includes error, "mutually exclusive"
  end

  private

  def coordinator(mode: :both)
    options = AcceptanceKit::UpgradeCoordinator::Options.new(
      target: "main", root: @root, mode: mode,
      kit_resolver: FixedKitResolver.new("b" * 64),
      action_resolver: FixedActionResolver.new
    )
    AcceptanceKit::UpgradeCoordinator.new(options)
  end

  def command(*args)
    output, error, status = Open3.capture3(*args)
    raise error unless status.success?

    output.strip
  end
end
