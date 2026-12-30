require "json"
require_relative "evidence/common"
require_relative "evidence/red"
require_relative "evidence/green"

module AcceptanceKit
  class Evidence
    def self.load(path)
      data = Validation.object(JSON.parse(File.read(path)), "evidence")
      validate(data)
    rescue JSON::ParserError => error
      raise Error, "invalid JSON: #{error.message}"
    rescue KeyError => error
      raise Error, "missing evidence field: #{error.key}"
    end

    def self.validate(data)
      data = Validation.object(data, "evidence")
      case data.fetch("schema")
      when "acceptance.red.v1" then RedEvidence.validate(data)
      when "acceptance.green.v1" then GreenEvidence.validate(data)
      else raise Error, "unsupported evidence schema"
      end
    end
  end
end
