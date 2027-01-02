# frozen_string_literal: true

require "digest"
require "fileutils"
require "json"
require "securerandom"
require_relative "../repository_cache"
require_relative "command_log"

module AcceptanceKit
  # Builds pinned implementation fixtures from shared cached repositories.
  class Fixture
    def initialize(work, repository_cache: nil, progress: nil)
      @work = File.join(work, "fixtures")
      @logs = File.join(File.dirname(@work), "logs")
      @progress = progress
      @repository_cache = repository_cache ||
                          RepositoryCache.new(progress: progress)
      @workspace = File.join(
        @repository_cache.state_root, "fixture-worktrees",
        "#{Process.pid}-#{SecureRandom.hex(8)}"
      )
      @cache = {}
    end

    def build(proof)
      target = proof.fetch("known_bad")
      key = cache_key(target)
      log = fixture_log(proof)
      return reuse_fixture(proof, key, log) if @cache.key?(key)

      build_fixture(proof, target, key, log)
    end

    def build_fixture(proof, target, key, log)
      report_started(proof, target)
      @cache[key] = create(target, key, log)
      report_ready(proof, @cache.fetch(key))
      @cache.fetch(key)
    end

    def reuse_fixture(proof, key, log)
      @progress&.event(
        "fixture.reused", "Reusing known-bad fixture in this run",
        proof_id: proof.fetch("id"), path: @cache.fetch(key)
      )
      reuse(key, log)
    end

    def report_started(proof, target)
      @progress&.event(
        "fixture.started", "Preparing the pinned known-bad implementation",
        proof_id: proof.fetch("id"), repository: target.fetch("repository"),
        revision: target.fetch("revision")
      )
    end

    def report_ready(proof, artifact)
      @progress&.event(
        "fixture.ready", "Known-bad fixture is ready",
        proof_id: proof.fetch("id"), artifact: artifact
      )
    end

    def fixture_log(proof)
      name = slug(proof.fetch("id"))
      File.join(@logs, "#{name}.fixture.log")
    end

    def cache_key(target)
      Digest::SHA256.hexdigest(JSON.generate(target))
    end

    def reuse(key, log)
      path = @cache.fetch(key)
      File.open(log, "a") { |file| file.puts "Fixture reused: #{path}" }
      path
    end

    def create(target, key, log)
      path = checkout(target, key, log)
      build_commands(target, path, log)
      artifact(target, path)
    end

    def checkout(target, key, log)
      path = @repository_cache.checkout(request(target, key))
      CommandLog.note(log, "repository-cache", path)
      path
    end

    def request(target, key)
      url = target.fetch(
        "clone_url", "https://github.com/#{target.fetch("repository")}.git"
      )
      RepositoryCache::Request.new(
        role: "implementations", url: url,
        revision: target.fetch("revision"),
        workspace: @workspace, name: key
      )
    end

    def build_commands(target, path, log)
      target.fetch("prepare", []).each_with_index do |args, index|
        label = "fixture prepare #{index + 1}"
        CommandLog.run(log, label, args, cwd: path, progress: @progress)
      end
      target.fetch("build").each_with_index do |args, index|
        label = "fixture build #{index + 1}"
        CommandLog.run(log, label, args, cwd: path, progress: @progress)
      end
    end

    def artifact(target, path)
      file = File.expand_path(target.fetch("artifact"), path)
      valid = file.start_with?(path + File::SEPARATOR)
      valid &&= File.file?(file) && File.executable?(file)
      raise Error, "fixture artifact is not executable" unless valid

      file
    end

    def slug(value)
      value.gsub(/[^a-z0-9._-]/i, "-")
    end
  end
end
