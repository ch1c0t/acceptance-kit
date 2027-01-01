# frozen_string_literal: true

require "open3"

module AcceptanceKit
  # Runs Git commands against a selected bare repository.
  class RepositoryCacheGit
    def initialize(path = nil)
      @prefix = ["--git-dir=#{path}"] if path
    end

    def run(*args)
      output, error, status = Open3.capture3("git", *@prefix, *args)
      return output.strip if status.success?

      tail = (output + error).lines.last(12).join
      raise Error, "git #{args.join(" ")} failed\n#{tail}"
    end

    def commit?(revision)
      _out, _err, status = Open3.capture3(
        "git", *@prefix, "cat-file", "-e", "#{revision}^{commit}"
      )
      status.success?
    end
  end
end
