# frozen_string_literal: true

module AcceptanceKit
  # Verifies a cached bare repository before reuse.
  class RepositoryCacheIntegrity
    def initialize(path, url, format, git)
      @path = path
      @url = url
      @format = format
      @git = git
    end

    def verify
      verify_directory
      verify_format
      verify_remote
    end

    private

    def verify_directory
      valid = File.directory?(@path) && !File.symlink?(@path)
      raise Error, "repository cache is not a directory" unless valid
    end

    def verify_format
      actual = @git.run("rev-parse", "--show-object-format")
      raise Error, "cached Git object format differs" unless actual == @format
    end

    def verify_remote
      actual = @git.run("remote", "get-url", "origin")
      raise Error, "cached repository remote differs" unless actual == @url
    end
  end
end
