# frozen_string_literal: true

require "uri"

module AcceptanceKit
  # Verifies revision identity and change URL pins in reproduction metadata.
  class ReproductionMetadataIdentity
    PIN_FIELDS = {
      "suite_repository" => %w[suite repository],
      "head_revision" => %w[suite revision],
      "base_revision" => %w[suite base_revision],
      "kit_revision" => %w[run kit_revision],
      "ruby_version" => %w[run ruby_version]
    }.freeze

    def initialize(evidence)
      @evidence = evidence
    end

    def call(data)
      validate_formats(data)
      validate_pins(data)
      validate_change(data)
    end

    private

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
      expected = @evidence.fetch("change")["id"]
      raise Error, "reproduction change ID differs from evidence" unless
        data["change_id"] == expected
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
  end
end
