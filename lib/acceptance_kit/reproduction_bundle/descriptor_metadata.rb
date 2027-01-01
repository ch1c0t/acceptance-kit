# frozen_string_literal: true

module AcceptanceKit
  # Verifies the embedded replay descriptor against archived metadata.
  class ReproductionDescriptorMetadata
    FIELDS = {
      "suite_repository" => "suite_repository",
      "pull_request_number" => "pull_request",
      "base_sha" => "base_revision",
      "head_sha" => "head_revision",
      "kit_sha" => "kit_revision",
      "git_object_format" => "git_object_format",
      "kit_git_object_format" => "kit_git_object_format",
      "expected_ruby" => "ruby_version",
      "change_id" => "change_id",
      "change_url" => "change_url",
      "protocol" => "replay_protocol",
      "minimum_gem_version" => "minimum_gem_version",
      "manifest_path" => "manifest_path",
      "suite_url" => "suite_url",
      "kit_url" => "kit_url"
    }.freeze

    def initialize(script, metadata)
      @script = script
      @metadata = metadata
    end

    def call
      descriptor = read_descriptor
      FIELDS.each { |field, key| compare(descriptor, field, key) }
    end

    private

    def read_descriptor
      source = File.read(@script)
      descriptor = ReproductionDescriptor.parse_script(source)
      ReproductionDescriptor.validate(descriptor)
    end

    def compare(descriptor, field, key)
      return if descriptor[field] == @metadata[key]

      raise Error, "reproduction descriptor #{field} differs from metadata"
    end
  end
end
