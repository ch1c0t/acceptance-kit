# frozen_string_literal: true

require "digest"
require "json"
require "uri"
require_relative "../runner/reproducer/descriptor"

module AcceptanceKit
  # Checks the reproduction pins against RED evidence and script bytes.
  class ReproductionMetadata
    PIN_FIELDS = {
      "suite_repository" => %w[suite repository],
      "head_revision" => %w[suite revision],
      "base_revision" => %w[suite base_revision],
      "kit_revision" => %w[run kit_revision],
      "ruby_version" => %w[run ruby_version]
    }.freeze

    DESCRIPTOR_FIELDS = {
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

    def initialize(path, evidence, script)
      @path = path
      @evidence = evidence
      @script = script
    end

    def call
      data = read
      validate_schema(data)
      validate_fields(data)
      validate_formats(data)
      validate_pins(data)
      validate_change(data)
      validate_descriptor(data)
      validate_digest(data)
      data.fetch("pull_request")
    rescue KeyError => e
      raise Error, "missing reproduction metadata field: #{e.key}"
    end

    private

    def read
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

    def validate_formats(data)
      suite = @evidence.fetch("suite")
      suite_format = object_format(suite.fetch("revision"))
      base_format = object_format(suite.fetch("base_revision"))
      kit_format = object_format(@evidence.fetch("run").fetch("kit_revision"))
      raise Error, "suite Git object format differs" unless
        data["git_object_format"] == suite_format
      raise Error, "suite base revision object format differs" unless
        base_format == suite_format
      raise Error, "Kit Git object format differs" unless
        data["kit_git_object_format"] == kit_format
    end

    def object_format(revision)
      revision.length == 64 ? "sha256" : "sha1"
    end

    def validate_pins(data)
      PIN_FIELDS.each do |field, path|
        value = path.reduce(@evidence) { |item, key| item.fetch(key) }
        raise Error, "reproduction #{field} differs from evidence" unless
          data[field] == value
      end
      raise Error, "reproduction change ID differs from evidence" unless
        data["change_id"] == @evidence.fetch("change")["id"]
    end

    def validate_change(data)
      url = @evidence.fetch("change").fetch("url")
      uri = URI.parse(url)
      expected = "/#{data.fetch("suite_repository")}/pull/#{data.fetch("pull_request")}"
      valid = uri.scheme == "https" && uri.host == "github.com"
      valid &&= uri.path == expected && data["change_url"] == url
      raise Error, "change URL does not match reproduction pins" unless valid
    rescue URI::InvalidURIError
      raise Error, "invalid change URL in RED evidence"
    end

    def validate_descriptor(data)
      return unless data.key?("replay_protocol")

      descriptor = ReproductionDescriptor.validate(
        ReproductionDescriptor.parse_script(File.read(@script))
      )
      DESCRIPTOR_FIELDS.each do |field, metadata|
        unless descriptor[field] == data[metadata]
          raise Error, "reproduction descriptor #{field} differs from metadata"
        end
      end
    end

    def validate_digest(data)
      digest = data.fetch("script_sha256")
      valid = digest.is_a?(String) && digest.match?(/\A[0-9a-f]{64}\z/)
      raise Error, "invalid reproduction script digest" unless valid
      raise Error, "reproduction script digest differs" unless
        Digest::SHA256.file(@script).hexdigest == digest
    end
  end
end
