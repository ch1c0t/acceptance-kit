require "json"
require_relative "evidence/common"
require_relative "evidence/red"
require_relative "evidence/green"

module AcceptanceKit
  class Evidence
    def self.load(path)
      data = JSON.parse(File.read(path))
      validate(data)
    rescue JSON::ParserError => error
      raise Error, "invalid JSON: #{error.message}"
    end

    def self.validate(data)
      case data.fetch("schema")
      when "acceptance.red.v1" then RedEvidence.validate(data)
      when "acceptance.green.v1" then GreenEvidence.validate(data)
      else raise Error, "unsupported evidence schema"
      end
    end
  end
end
