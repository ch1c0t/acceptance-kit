# frozen_string_literal: true

require "open3"
require "tempfile"

module AcceptanceKit
  # Applies validated file changes with rollback on partial failure.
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
      staged = []
      begin
        changes.each { |change| staged << stage(change) }
        apply_staged(staged)
      ensure
        close_staged(staged)
      end
    end

    def apply_staged(staged)
      applied = []
      staged.each do |temporary, change|
        File.rename(temporary.path, change.path)
        applied << change
      end
    rescue StandardError => e
      rollback(applied)
      raise Error, "upgrade failed: #{e.message}"
    end

    def close_staged(staged)
      staged.each { |temporary, _change| temporary.close! } # rubocop:disable Style/HashEachMethods -- staged is an Array of pairs
    end

    def stage(change)
      temporary = Tempfile.new(
        [".acceptance-kit-upgrade-", ".tmp"],
        File.dirname(change.path)
      )
      write_temporary(temporary, change)
      [temporary, change]
    rescue StandardError
      temporary&.close!
      raise
    end

    def write_temporary(temporary, change)
      mode = File.stat(change.path).mode & 0o777
      temporary.binmode
      temporary.write(change.updated)
      temporary.flush
      temporary.fsync
      File.chmod(mode, temporary.path)
      temporary.close
    end

    def rollback(changes)
      changes.reverse_each { |change| rollback_file(change) }
    end

    def rollback_file(change)
      mode = File.stat(change.path).mode & 0o777
      Tempfile.create(
        [".acceptance-kit-rollback-", ".tmp"],
        File.dirname(change.path)
      ) do |file|
        restore(file, change, mode)
      end
    end

    def restore(file, change, mode)
      file.binmode
      file.write(change.original)
      file.flush
      file.fsync
      File.chmod(mode, file.path)
      File.rename(file.path, change.path)
    end
  end
end
