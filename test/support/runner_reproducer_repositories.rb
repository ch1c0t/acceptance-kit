# frozen_string_literal: true

require "fileutils"

# Creates local remotes and revisions for standalone replay integration tests.
class ReproductionGitRepositories
  FAKE_KIT = <<~'SCRIPT'
    require "fileutils"
    require "json"
    options = ARGV.drop(1).each_slice(2).to_h
    root = options.fetch("--root")
    proof = options.fetch("--proof", "proof.one")
    FileUtils.mkdir_p(File.join(root, "build"))
    evidence = { "status" => "verified",
                 "proofs" => [{ "id" => proof, "status" => "verified" }] }
    path = File.join(root, "build", "acceptance.red-evidence.json")
    File.write(path, JSON.generate(evidence))
    puts "fake prove: " + ARGV.join(" ")
  SCRIPT

  def suite(root)
    work, remote, base, head = source_repository(root, "suite")
    git("--git-dir=#{remote}", "update-ref", "refs/pull/24/head", head)
    { work: work, remote: remote, base: base, head: head }
  end

  def kit(root)
    work = File.join(root, "kit work")
    remote = File.join(root, "kit-remote.git")
    create_kit_worktree(work)
    revision = git("-C", work, "rev-parse", "HEAD")
    git("init", "--bare", "--quiet", remote)
    git("-C", work, "push", remote, "HEAD:refs/heads/main")
    { remote: remote, revision: revision }
  end

  def advance_suite(suite)
    work = suite.fetch(:work)
    remote = suite.fetch(:remote)
    File.write(File.join(work, "changed-again"), "moved\n")
    git("-C", work, "add", "changed-again")
    git("-C", work, "commit", "-m", "move PR head")
    git("-C", work, "push", remote, "HEAD:refs/heads/main")
    revision = git("-C", work, "rev-parse", "HEAD")
    git("--git-dir=#{remote}", "update-ref", "refs/pull/24/head", revision)
  end

  def common_dir(path)
    value = git("-C", path, "rev-parse", "--git-common-dir")
    File.expand_path(value, path)
  end

  private

  def create_kit_worktree(work)
    FileUtils.mkdir_p(File.join(work, "bin"))
    git("init", "--quiet", work)
    configure_git(work)
    write_fake_kit(work)
    commit_fake_kit(work)
  end

  def write_fake_kit(work)
    File.write(File.join(work, "bin/acceptance-kit"), FAKE_KIT)
  end

  def commit_fake_kit(work)
    git("-C", work, "add", "bin/acceptance-kit")
    git("-C", work, "commit", "-m", "fake kit")
  end

  def source_repository(root, name)
    work = File.join(root, "#{name} work")
    remote = File.join(root, "#{name}-remote.git")
    git("init", "--quiet", work)
    configure_git(work)
    create_source_commits(work)
    base = git("-C", work, "rev-parse", "HEAD~1")
    head = git("-C", work, "rev-parse", "HEAD")
    git("init", "--bare", "--quiet", remote)
    git("-C", work, "push", remote, "HEAD:refs/heads/main")
    [work, remote, base, head]
  end

  def create_source_commits(work)
    File.write(File.join(work, "source"), "base\n")
    git("-C", work, "add", "source")
    git("-C", work, "commit", "-m", "base")
    File.write(File.join(work, "source"), "head\n")
    git("-C", work, "commit", "-am", "head")
  end

  def configure_git(path)
    git("-C", path, "config", "user.name", "Reproduction Test")
    git("-C", path, "config", "user.email", "replay@example.test")
  end

  def git(*args)
    output, error, status = Open3.capture3("git", *args)
    raise error unless status.success?

    output.strip
  end
end
