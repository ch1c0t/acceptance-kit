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

# Tests resolution of branches, tags, and immutable Git revisions.
class KitRevisionResolverTest < Minitest::Test
  def setup
    @root = Dir.mktmpdir("kit-revision-resolver")
    @remote = File.join(@root, "kit.git")
    @work = File.join(@root, "work")
    initialize_repositories
    create_initial_commit
    publish_main
    create_annotated_tag
  end

  def initialize_repositories
    command("git", "init", "--bare", "--quiet", @remote)
    command("git", "init", "--quiet", "--initial-branch=main", @work)
  end

  def create_initial_commit
    File.write(File.join(@work, "README.md"), "kit\n")
    command("git", "-C", @work, "add", "README.md")
    commit_fixture(@work, "fixture")
    @revision = command("git", "-C", @work, "rev-parse", "HEAD")
  end

  def publish_main
    command("git", "-C", @work, "remote", "add", "origin", @remote)
    command("git", "-C", @work, "push", "--quiet", "origin", "main")
  end

  def create_annotated_tag
    command("git", "-C", @work, "-c", "user.name=Test",
            "-c", "user.email=test@example.com", "tag", "-a", "v1.0", "-m", "v1.0")
    command("git", "-C", @work, "push", "--quiet", "origin", "v1.0")
  end

  def commit_fixture(path, message)
    command("git", "-C", path, "-c", "user.name=Test",
            "-c", "user.email=test@example.com", "commit", "-m", message)
  end

  def teardown
    FileUtils.remove_entry(@root)
  end

  def test_resolves_branch
    assert_equal @revision,
                 AcceptanceKit::KitRevisionResolver.resolve(@remote, "main")
  end

  def test_resolves_annotated_tag_to_commit
    assert_equal @revision,
                 AcceptanceKit::KitRevisionResolver.resolve(@remote, "v1.0")
  end

  def test_resolves_full_commit_sha
    assert_equal @revision,
                 AcceptanceKit::KitRevisionResolver.resolve(@remote, @revision)
  end

  def test_resolves_sha256_commit
    Dir.mktmpdir("kit-sha256") do |root|
      remote, work = sha256_repositories(root)
      revision = create_sha256_commit(work, remote)
      assert_equal 64, revision.size
      assert_equal revision,
                   AcceptanceKit::KitRevisionResolver.resolve(remote, revision)
    end
  end

  def sha256_repositories(root)
    remote = File.join(root, "kit.git")
    work = File.join(root, "work")
    command("git", "init", "--bare", "--quiet",
            "--object-format=sha256", remote)
    command("git", "init", "--quiet", "--object-format=sha256",
            "--initial-branch=main", work)
    [remote, work]
  end

  def create_sha256_commit(work, remote)
    File.write(File.join(work, "README.md"), "kit\\n")
    command("git", "-C", work, "add", "README.md")
    commit_fixture(work, "fixture")
    command("git", "-C", work, "remote", "add", "origin", remote)
    command("git", "-C", work, "push", "--quiet", "origin", "main")
    command("git", "-C", work, "rev-parse", "HEAD")
  end

  def test_rejects_ambiguous_short_ref
    command("git", "-C", @work, "tag", "main")
    command("git", "-C", @work, "push", "--quiet", "origin", "refs/tags/main")
    assert_raises(AcceptanceKit::Error) do
      AcceptanceKit::KitRevisionResolver.resolve(@remote, "main")
    end
  end

  private

  def command(*args)
    output, error, status = Open3.capture3(*args)
    raise error unless status.success?

    output.strip
  end
end

# Tests safe and minimal updates to the Acceptance Kit manifest revision.
class KitUpgraderTest < Minitest::Test
  def setup
    @root = Dir.mktmpdir("kit-upgrader")
    create_manifest
    initialize_manifest_repository
    set_revisions
  end

  def create_manifest
    @path = File.join(@root, ".acceptance-kit.yml")
    @source = File.read(File.join(ROOT, "examples/proof-manifest.yml"))
    File.write(@path, @source)
  end

  def initialize_manifest_repository
    command("git", "init", "--quiet", @root)
    command("git", "-C", @root, "add", ".acceptance-kit.yml")
    commit_manifest
  end

  def set_revisions
    @current = AcceptanceKit::Manifest.load(@path)
                                      .fetch("acceptance_kit").fetch("revision")
    @next_revision = "b" * @current.size
  end

  def teardown
    FileUtils.remove_entry(@root)
  end

  def test_changes_only_the_kit_revision
    expected = @source.sub(
      "  revision: #{@current}\n",
      "  revision: #{@next_revision}\n"
    )
    capture_io { assert_equal 0, upgrader.call }
    assert_revision_updated(expected)
  end

  def assert_revision_updated(expected)
    assert_equal expected, File.read(@path)
    manifest = AcceptanceKit::Manifest.load(@path)
    assert_equal @next_revision, manifest.dig("acceptance_kit", "revision")
  end

  def test_preserves_quotes_and_trailing_comment
    source = @source.sub(
      "  revision: #{@current}\n",
      "  revision: \"#{@current}\" # keep this comment\n"
    )
    File.write(@path, source)
    commit_manifest
    expected = source.sub("\"#{@current}\"", @next_revision)
    capture_io { upgrader.call }
    assert_equal expected, File.read(@path)
  end

  def test_refuses_to_overwrite_a_dirty_manifest
    File.write(@path, "#{@source}# local change\n")
    original = File.read(@path)
    error = assert_raises(AcceptanceKit::Error) { upgrader.call }
    assert_includes error.message, "local changes"
    assert_equal original, File.read(@path)
  end

  def test_refuses_to_overwrite_a_staged_manifest
    File.write(@path, "#{@source}# staged change\\n")
    command("git", "-C", @root, "add", ".acceptance-kit.yml")
    error = assert_raises(AcceptanceKit::Error) { upgrader.call }
    assert_includes error.message, "local changes"
  end

  def test_refuses_an_untracked_manifest
    command("git", "-C", @root, "rm", "--cached", "--quiet",
            ".acceptance-kit.yml")
    command("git", "-C", @root, "-c", "user.name=Test",
            "-c", "user.email=test@example.com", "commit", "-m", "remove manifest")
    error = assert_raises(AcceptanceKit::Error) { upgrader.call }
    assert_includes error.message, "local changes"
    assert File.file?(@path)
  end

  def test_does_not_rewrite_an_already_selected_revision
    command = AcceptanceKit::KitUpgrader.new(
      target: "main", manifest: ".acceptance-kit.yml", root: @root,
      resolver: FixedKitResolver.new(@current)
    )
    capture_io { assert_equal 0, command.call }
    assert_equal @source, File.read(@path)
  end

  private

  def upgrader
    AcceptanceKit::KitUpgrader.new(
      target: "main", manifest: ".acceptance-kit.yml", root: @root,
      resolver: FixedKitResolver.new(@next_revision)
    )
  end

  def commit_manifest
    command("git", "-C", @root, "add", ".acceptance-kit.yml")
    command("git", "-C", @root, "-c", "user.name=Test",
            "-c", "user.email=test@example.com", "commit", "-m", "quoted manifest")
  end

  def command(*args)
    output, error, status = Open3.capture3(*args)
    raise error unless status.success?

    output.strip
  end
end

# Tests command-line validation for Acceptance Kit upgrades.
class UpgradeCommandTest < Minitest::Test
  def test_requires_an_explicit_target
    _output, error = capture_io do
      assert_equal 1, AcceptanceKit::CLI.call(["upgrade"])
    end
    assert_includes error, "missing --to REF"
  end

  def test_rejects_unexpected_arguments
    _output, error = capture_io do
      assert_equal 1, AcceptanceKit::CLI.call(["upgrade", "--to", "main", "extra"])
    end
    assert_includes error, "unexpected arguments"
  end
end
