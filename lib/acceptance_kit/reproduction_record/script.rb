# frozen_string_literal: true

require "cgi"
require "digest"
require_relative "../runner/reproducer/script"

module AcceptanceKit
  # Extracts and authenticates the canonical Ruby launcher in a record.
  class ReproductionRecordScript
    def initialize(record)
      @record = record
    end

    def call
      encoded = @record.body.scan(%r{<pre>(.*?)</pre>}m)
      raise Error, "record must contain one Ruby launcher" unless
        encoded.size == 1

      script = CGI.unescapeHTML(encoded.first.first)
      verify_digest(script)
      descriptor = ReproductionDescriptor.validate(
        ReproductionDescriptor.parse_script(script)
      )
      verify_launcher(script, descriptor)
      descriptor
    end

    private

    def verify_digest(script)
      actual = Digest::SHA256.hexdigest(script)
      raise Error, "reproduction script digest differs" unless
        actual == @record.digest
    end

    def verify_launcher(script, descriptor)
      valid = script == ReproductionScript.render(descriptor)
      raise Error, "record launcher is not canonical" unless valid
    end
  end
end
