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
      id = item["id"]
      valid = id.nil? || (id.is_a?(String) && !id.empty?) ||
              id.is_a?(Integer)
      raise Error, "invalid run ID" unless valid

      url(item["url"], "run URL") if item.key?("url")
      Validation.revision(item["kit_revision"], "kit revision") if
        item.key?("kit_revision")
      Validation.string(item["ruby_version"], "Ruby version") if
        item.key?("ruby_version")
      Validation.integer(item.fetch("attempt", 1), "run attempt",
                         minimum: 1)
      Time.iso8601(Validation.string(item["started_at"], "started_at")) if
        item.key?("started_at")
      item
    rescue ArgumentError, TypeError
      raise Error, "started_at must be an ISO 8601 timestamp"
    end
  end
end
