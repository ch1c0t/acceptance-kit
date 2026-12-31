# frozen_string_literal: true

require_relative "test_helper"
require "fileutils"
require "tmpdir"

# Supplies deterministic Action releases to workflow-upgrader tests.
class FixedActionRevisionResolver
  attr_reader :calls

  def initialize
    @calls = []
  end

  def resolve(repository, major)
    @calls << [repository, major]
    AcceptanceKit::ActionRelease.new(
      version: "#{major}.9.9",
      revision: "c" * 40
    )
  end
end

# Covers source-preserving Action workflow preparation.
class ActionUpgraderTest < Minitest::Test
  def setup
    @root = Dir.mktmpdir("action-upgrader")
    @directory = File.join(@root, ".github/workflows")
    FileUtils.mkdir_p(@directory)
    @path = File.join(@directory, "ci.yml")
    @resolver = FixedActionRevisionResolver.new
    @upgrader = AcceptanceKit::ActionUpgrader.new(
      root: @root, resolver: @resolver
    )
  end

  def teardown
    FileUtils.remove_entry(@root)
  end

  def test_rewrites_refs_and_preserves_quotes_and_comments
    change = prepare(workflow_source)
    sha = "c" * 40
    assert_includes change.updated, "actions/checkout@#{sha} # 4.9.9; keep"
    assert_includes change.updated, %("ruby/setup-ruby@#{sha}" # 3.9.9; keep)
    assert_includes change.updated, %('org/example/action@#{sha}' # 2.9.9)
    expected = [
      ["actions/checkout", 4],
      ["ruby/setup-ruby", 3],
      ["org/example", 2],
      ["actions/cache", 4]
    ]
    assert_equal expected, @resolver.calls
  end

  def test_skips_local_docker_and_expression_references
    source = <<~YAML
      jobs:
        test:
          steps:
            - uses: ./local
            - uses: docker://example/image
            - uses: ${{ matrix.action }}
    YAML
    write_source(source)
    assert_empty @upgrader.prepare
    assert_empty @resolver.calls
  end

  def test_requires_a_version_comment_for_existing_sha_pins
    source = "jobs:\n  test:\n    steps:\n      - uses: actions/checkout@#{'a' * 40}\n"
    assert_upgrade_error(source, "cannot infer Action major")
  end

  def test_rejects_unsupported_refs
    source = "jobs:\n  test:\n    steps:\n      - uses: actions/checkout@main\n"
    assert_upgrade_error(source, "unsupported Action reference")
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

  def workflow_source
    <<~YAML
      jobs:
        test:
          steps:
            - uses: actions/checkout@v4 # v4.1.0; keep
            - uses: "ruby/setup-ruby@v3" # keep
            - uses: 'org/example/action@v2' # v2.1.0
            - uses: actions/cache@#{'a' * 40} # v4.2.0
    YAML
  end
end
