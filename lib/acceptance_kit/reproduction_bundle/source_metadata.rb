# frozen_string_literal: true

require "digest"

module AcceptanceKit
  # Verifies that a replay archive matches both metadata and script pins.
  class ReproductionSourceMetadata
    def initialize(script, archive, digest)
      @script = script
      @archive = archive
      @digest = digest
    end

    def call
      validate_digest
      validate_archive
      validate_script_pin
    end

    private

    def validate_digest
      valid = @digest.is_a?(String) && @digest.match?(/\A[0-9a-f]{64}\z/)
      raise Error, "invalid source archive digest" unless valid
    end

    def validate_archive
      valid = @archive && File.file?(@archive) && !File.symlink?(@archive)
      raise Error, "missing source archive" unless valid
      raise Error, "source archive digest differs" unless
        Digest::SHA256.file(@archive).hexdigest == @digest
    end

    def validate_script_pin
      pin = File.read(@script).match(
        /^SOURCE_ARCHIVE_SHA256 = "([0-9a-f]{64})"$/
      )
      raise Error, "source archive script pin differs" unless
        pin && pin[1] == @digest
    end
  end
end
