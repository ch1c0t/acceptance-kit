require "time"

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
      item = repository(data, "change")
      Validation.integer(item.fetch("pull_request"), "pull request", minimum: 1)
      Validation.revision(item.fetch("revision"), "change revision")
      item
    end

    def run(data)
      item = Validation.object(data.fetch("run"), "run")
      Validation.integer(item.fetch("attempt", 1), "run attempt", minimum: 1)
      Time.iso8601(Validation.string(item["started_at"], "started_at")) if
        item.key?("started_at")
      item
    rescue ArgumentError, TypeError
      raise Error, "started_at must be an ISO 8601 timestamp"
    end
  end
end
