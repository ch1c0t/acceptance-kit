# frozen_string_literal: true

require "open3"
require_relative "upgrade_file_writer"

module AcceptanceKit
  # Verifies and previews the files that are about to be upgraded.
  class UpgradeTransaction
    def initialize(root)
      @root = File.expand_path(root)
    end

    def apply(changes)
      changes = changes.compact
      return no_changes if changes.empty?

      changes.each { |change| verify(change) }
      preview(changes)
      apply_files(changes)
      changes.each { |change| puts "Updated #{change.relative_path}" }
      0
    end

    private

    def no_changes
      puts "No updates available."
      0
    end

    def verify(change)
      verify_not_symlink(change)
      verify_git_clean(change)
      verify_original(change)
    end

    def verify_not_symlink(change)
      return unless File.symlink?(change.path)

      raise Error, "refusing symlink: #{change.relative_path}"
    end

    def verify_git_clean(change)
      output, error, status = Open3.capture3(
        "git", "-C", @root, "status", "--porcelain",
        "--untracked-files=all", "--", change.relative_path
      )
      raise Error, "cannot inspect #{change.relative_path}: #{error.strip}" unless
        status.success?
      raise Error, "local changes in #{change.relative_path}" unless
        output.empty?
    end

    def verify_original(change)
      return if File.binread(change.path) == change.original

      raise Error, "#{change.relative_path} changed during upgrade"
    end

    def preview(changes)
      puts "Upgrade preview:"
      changes.each do |change|
        puts "  #{change.relative_path}"
        change.summary.each_line { |line| puts "    #{line.strip}" }
      end
    end

    def apply_files(changes)
      UpgradeFileWriter.new.apply(changes)
    end
  end
end
