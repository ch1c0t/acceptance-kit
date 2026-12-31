# frozen_string_literal: true

require "time"
require "uri"

module AcceptanceKit
  # Shared validators for evidence identity, references, and run metadata.
  module EvidenceCommon
    module_function

    def repository(data, key)
      item = Validation.object(data.fetch(key), key)
      Validation.repository(item.fetch("repository"), "#{key} repository")
      item
    end

    def pinned(data, key)
      item = repository(data, key)
      Validation.revision(item.fetch("revision"), "#{key} revision")
      Validation.revision(item["base_revision"], "#{key} base revision") if
        item.key?("base_revision")
      item
    end

    def url(value, name)
      uri = URI.parse(Validation.string(value, name))
      valid = uri.is_a?(URI::HTTP) && uri.host
      raise Error, "#{name} must be an absolute URL" unless valid
    rescue URI::InvalidURIError
      raise Error, "#{name} must be valid"
    end

    def change(data)
      item = pinned(data, "change")
      Validation.string(item["id"], "change ID") if item.key?("id")
      url(item["url"], "change URL") if item.key?("url")
      item
    end

    def run(data)
      item = Validation.object(data.fetch("run"), "run")
      validate_run_id(item["id"])
      validate_run_metadata(item)
      item
    rescue ArgumentError, TypeError
      raise Error, "started_at must be an ISO 8601 timestamp"
    end

    def validate_run_id(value)
      valid = value.nil? || (value.is_a?(String) && !value.empty?) ||
              value.is_a?(Integer)
      raise Error, "invalid run ID" unless valid
    end

    def validate_run_metadata(item)
      url(item["url"], "run URL") if item.key?("url")
      Validation.revision(item["kit_revision"], "kit revision") if
        item.key?("kit_revision")
      Validation.string(item["ruby_version"], "Ruby version") if
        item.key?("ruby_version")
      Validation.integer(item.fetch("attempt", 1), "run attempt",
                         minimum: 1)
      validate_started_at(item["started_at"]) if item.key?("started_at")
    end

    def validate_started_at(value)
      Time.iso8601(Validation.string(value, "started_at"))
    end
  end
end
