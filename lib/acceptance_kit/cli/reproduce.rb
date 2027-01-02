# frozen_string_literal: true

require "net/http"
require "openssl"
require "timeout"
require_relative "../reproduction_options"

module AcceptanceKit
  # Validates and replays a downloaded bundle or permanent RED record.
  module CLI
    def self.reproduce(args)
      values = reproduction_options(args)
      return replay_record(values) if values[:record]

      ReproductionBundle.new(values[:directory], values[:proof]).call
    rescue Error, OptionParser::ParseError, SystemCallError, SocketError,
           Timeout::Error, Net::HTTPError, OpenSSL::SSL::SSLError, KeyError => e
      warn "RED reproduction failed: #{e.message}"
      1
    end

    def self.reproduction_options(args)
      ReproductionOptions.new(args).call
    end

    def self.replay_record(values)
      ReproductionRecord.new(
        values[:record], head: values[:head]
      ).call(execute: values[:execute], proof_id: values[:proof])
    end
  end
end
