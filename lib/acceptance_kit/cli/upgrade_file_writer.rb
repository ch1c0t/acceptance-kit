# frozen_string_literal: true

require "tempfile"

module AcceptanceKit
  # Stages file replacements and rolls back partial writes on failure.
  class UpgradeFileWriter
    def apply(changes)
      staged = []
      begin
        changes.each { |change| staged << stage(change) }
        replace(staged)
      ensure
        close_staged(staged)
      end
    end

    private

    def replace(staged)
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
