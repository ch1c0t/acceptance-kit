# frozen_string_literal: true

require "fileutils"

module AcceptanceKit
  # Validates archive input and output paths before reading or writing.
  class SourceArchivePaths
    def initialize(options)
      @root = File.realpath(options.root)
      @manifest = File.expand_path(options.manifest)
      @evidence = File.expand_path(options.evidence)
      @output = File.expand_path(options.output)
    end

    def validate
      validate_workspace_paths
      validate_inputs
      validate_output
    end

    private

    def validate_workspace_paths
      [@manifest, @evidence, @output].each do |path|
        parent = prospective_parent(path)
        next if parent == @root || parent.start_with?("#{@root}/")

        raise Error, "archive path escapes the suite workspace"
      end
    end

    def prospective_parent(path)
      parent = File.dirname(path)
      missing = []
      until File.exist?(parent) || File.symlink?(parent)
        missing.unshift(File.basename(parent))
        parent = File.dirname(parent)
      end
      File.join(File.realpath(parent), *missing)
    end

    def validate_inputs
      regular_file!(@manifest, "manifest")
      regular_file!(@evidence, "evidence")
    end

    def validate_output
      generated = %w[
        acceptance.red-reproduce.rb acceptance.red-reproduction.json
      ].map { |name| File.join(File.dirname(@evidence), name) }
      protected = [@manifest, @evidence, *generated]
      raise Error, "source archive output conflicts with proof input" if
        protected.include?(@output)
      raise Error, "source archive output is a symlink" if File.symlink?(@output)
    end

    def regular_file!(path, name)
      valid = File.file?(path) && !File.symlink?(path)
      raise Error, "missing or unsafe #{name} file" unless valid
    end
  end
end
