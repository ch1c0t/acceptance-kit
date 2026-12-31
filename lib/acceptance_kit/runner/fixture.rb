# frozen_string_literal: true

require "digest"
require "fileutils"
require "json"
require_relative "command_log"

module AcceptanceKit
  # Builds and caches executable fixtures at the configured known-bad revisions.
  class Fixture
    def initialize(work)
      @work = File.join(work, "fixtures")
      @logs = File.join(File.dirname(@work), "logs")
      @cache = {}
    end

    def build(proof)
      target = proof.fetch("known_bad")
      name = slug(proof.fetch("id"))
      log = File.join(@logs, "#{name}.fixture.log")
      key = cache_key(target)
      return reuse(key, log) if @cache.key?(key)

      @cache[key] = create(target, key, log)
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
      path = File.join(@work, key)
      FileUtils.rm_rf(path)
      FileUtils.mkdir_p(@work)
      clone(target, path, log)
      checkout(target, path, log)
      build_commands(target, path, log)
      artifact(target, path)
    end

    def clone(target, path, log)
      url = target.fetch("clone_url",
                         "https://github.com/#{target.fetch("repository")}.git")
      env = git_environment(target.fetch("revision"))
      CommandLog.run(log, "clone",
                     ["git", "clone", "--no-checkout", url, path],
                     cwd: @work, env: env)
    end

    def git_environment(revision)
      keys = %w[GIT_CONFIG_COUNT GIT_CONFIG_KEY_0 GIT_CONFIG_VALUE_0]
      return keys.to_h { |key| [key, nil] } if revision.length == 40

      { "GIT_CONFIG_COUNT" => "1",
        "GIT_CONFIG_KEY_0" => "init.defaultObjectFormat",
        "GIT_CONFIG_VALUE_0" => "sha256" }
    end

    def checkout(target, path, log)
      CommandLog.run(log, "checkout",
                     ["git", "checkout", "--detach", target.fetch("revision")],
                     cwd: path)
    end

    def build_commands(target, path, log)
      target.fetch("prepare", []).each_with_index do |args, index|
        CommandLog.run(log, "prepare #{index + 1}", args, cwd: path)
      end
      target.fetch("build").each_with_index do |args, index|
        CommandLog.run(log, "build #{index + 1}", args, cwd: path)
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
