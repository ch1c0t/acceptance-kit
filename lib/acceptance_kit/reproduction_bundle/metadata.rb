# frozen_string_literal: true

require "digest"
require "json"
require_relative "source_metadata"
require_relative "metadata_identity"

module AcceptanceKit
  # Checks reproduction pins against RED evidence, script, and source bytes.
  class ReproductionMetadata
    def initialize(path, evidence, script, source_archive = nil)
      @path = path
      @evidence = evidence
      @script = script
      @source_archive = source_archive
      @identity = ReproductionMetadataIdentity.new(evidence)
    end

    def call
      data = read
      validate_schema(data)
      validate_fields(data)
      @identity.call(data)
      validate_digest(data)
      validate_source_archive(data)
      data.fetch("pull_request")
    rescue KeyError => e
      raise Error, "missing reproduction metadata field: #{e.key}"
    end

    private

    def read
      valid = File.file?(@path) && !File.symlink?(@path)
      raise Error, "missing or unsafe reproduction metadata" unless valid
      Validation.object(JSON.parse(File.read(@path)), "reproduction metadata")
    rescue JSON::ParserError => e
      raise Error, "invalid reproduction metadata: #{e.message}"
    end

    def validate_schema(data)
      valid = data["schema"] == "acceptance.red.reproduction.v1"
      raise Error, "unsupported reproduction metadata schema" unless valid
    end

    def validate_fields(data)
      Validation.repository(data.fetch("suite_repository"), "suite repository")
      Validation.integer(data.fetch("pull_request"), "pull request", minimum: 1)
      %w[base_revision head_revision kit_revision].each do |field|
        Validation.revision(data.fetch(field), field)
      end
      Validation.string(data.fetch("ruby_version"), "Ruby version")
    end

    def validate_digest(data)
      valid = File.file?(@script) && !File.symlink?(@script)
      raise Error, "missing or unsafe reproduction script" unless valid
      digest = data.fetch("script_sha256")
      valid = digest.is_a?(String) && digest.match?(/\A[0-9a-f]{64}\z/)
      raise Error, "invalid reproduction script digest" unless valid
      raise Error, "reproduction script digest differs" unless
        Digest::SHA256.file(@script).hexdigest == digest
    end

    def validate_source_archive(data)
      digest = data["source_archive_sha256"]
      raise Error, "source archive digest is missing" if
        @source_archive && !digest
      return unless digest

      ReproductionSourceMetadata.new(@script, @source_archive, digest).call
    end
  end
end
