require "digest"
require "fileutils"
require "json"

module AcceptanceKit
  class Fixture
    def initialize(work)
      @work = File.join(work, "fixtures")
      @cache = {}
    end

    def build(proof)
      target = proof.fetch("known_bad")
      key = Digest::SHA256.hexdigest(JSON.generate(target))
      return @cache.fetch(key) if @cache.key?(key)
      path = File.join(@work, key)
      FileUtils.rm_rf(path)
      FileUtils.mkdir_p(@work)
      clone(target, path)
      checkout(target, path)
      build_commands(target, path)
      @cache[key] = artifact(target, path)
    end

    def clone(target, path)
      url = target.fetch("clone_url",
        "https://github.com/#{target.fetch("repository")}.git")
      env = git_environment(target.fetch("revision"))
      Command.run(["git", "clone", "--no-checkout", url, path],
        cwd: @work, env: env)
    end

    def git_environment(revision)
      keys = %w[GIT_CONFIG_COUNT GIT_CONFIG_KEY_0 GIT_CONFIG_VALUE_0]
      return keys.to_h { |key| [key, nil] } if revision.length == 40
      {"GIT_CONFIG_COUNT" => "1",
        "GIT_CONFIG_KEY_0" => "init.defaultObjectFormat",
        "GIT_CONFIG_VALUE_0" => "sha256"}
    end

    def checkout(target, path)
      Command.run(["git", "checkout", "--detach",
        target.fetch("revision")], cwd: path)
    end

    def build_commands(target, path)
      target.fetch("prepare", []).each do |args|
        Command.run(args, cwd: path)
      end
      target.fetch("build").each do |args|
        Command.run(args, cwd: path)
      end
    end

    def artifact(target, path)
      file = File.expand_path(target.fetch("artifact"), path)
      valid = file.start_with?(path + File::SEPARATOR)
      valid &&= File.file?(file) && File.executable?(file)
      raise Error, "fixture artifact is not executable" unless valid
      file
    end
  end
end
