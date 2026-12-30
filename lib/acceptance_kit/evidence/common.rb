require "time"
require "uri"

module AcceptanceKit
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
      item
    end

    def change(data)
      item = pinned(data, "change")
      Validation.string(item["id"], "change ID") if item.key?("id")
      if item.key?("url")
        uri = URI.parse(Validation.string(item["url"], "change URL"))
        valid = uri.is_a?(URI::HTTP) && uri.host
        raise Error, "change URL must be absolute" unless valid
      end
      item
    rescue URI::InvalidURIError
      raise Error, "change URL must be valid"
    end

    def run(data)
      item = Validation.object(data.fetch("run"), "run")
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
