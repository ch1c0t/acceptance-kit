# frozen_string_literal: true

require_relative "test_helper"
require "fileutils"
require "open3"
require "tmpdir"

# Exercises stable release selection against local Git repositories.
class ActionRevisionResolverTest < Minitest::Test
  def setup
    @root = Dir.mktmpdir("action-revision-resolver")
    create_repositories
    create_commit
    push_main
  end

  def teardown
    FileUtils.remove_entry(@root)
  end

  def test_selects_highest_stable_tag_and_peels_annotated_tags
    add_tag("v4.2.0")
    add_tag("v4.10.1", annotated: true)
    add_tag("v4.99.0-rc.1")
    add_tag("v5.0.0")
    release = resolver.resolve(@remote, 4)
    assert_equal "v4.10.1", release.version
    assert_equal @revision, release.revision
  end

  def test_rejects_a_major_without_a_stable_release
    add_tag("v4.1.0")
    error = assert_raises(AcceptanceKit::Error) { resolver.resolve(@remote, 3) }
    assert_includes error.message, "no stable release"
  end

  def test_reports_a_remote_lookup_failure
    missing = File.join(@root, "missing.git")
    error = assert_raises(AcceptanceKit::Error) do
      resolver.resolve(missing, 4)
    end
    assert_includes error.message, "cannot list tags"
  end

  private

  def create_repositories
    @remote = File.join(@root, "remote.git")
    @work = File.join(@root, "work")
    command("git", "init", "--bare", "--quiet", @remote)
    command("git", "init", "--quiet", "--initial-branch=main", @work)
  end

  def create_commit
    File.write(File.join(@work, "README.md"), "fixture\n")
    command("git", "-C", @work, "add", "README.md")
    command("git", "-C", @work, "-c", "user.name=Test",
            "-c", "user.email=test@example.com", "commit", "-m", "fixture")
    @revision = command("git", "-C", @work, "rev-parse", "HEAD")
  end

  def push_main
    command("git", "-C", @work, "remote", "add", "origin", @remote)
    command("git", "-C", @work, "push", "--quiet", "origin", "main")
  end

  def add_tag(name, annotated: false)
    arguments = annotated ? ["tag", "-a", name, "-m", name] : ["tag", name]
    command("git", "-C", @work, "-c", "user.name=Test",
            "-c", "user.email=test@example.com", *arguments)
    command("git", "-C", @work, "push", "--quiet", "origin", name)
  end

  def resolver
    @resolver ||= AcceptanceKit::ActionRevisionResolver.new
  end

  def command(*arguments)
    output, error, status = Open3.capture3(*arguments)
    raise error unless status.success?

    output.strip
  end
end
