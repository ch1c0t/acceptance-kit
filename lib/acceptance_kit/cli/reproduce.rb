# frozen_string_literal: true

require "net/http"
require "openssl"
require "optparse"
require "timeout"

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

    def self.replay_record(values)
      ReproductionRecord.new(
        values[:record], head: values[:head]
      ).call(execute: values[:execute], proof_id: values[:proof])
    end

    def self.reproduction_options(args)
      values = { proof: nil, execute: false, head: nil }
      OptionParser.new do |opts|
        opts.banner = "usage: acceptance-kit reproduce (--record URL | --artifact-dir PATH)"
        opts.on("--artifact-dir PATH") { |value| values[:directory] = value }
        opts.on("--record URL") { |value| values[:record] = value }
        opts.on("--head SHA") { |value| values[:head] = value }
        opts.on("--proof ID") { |value| values[:proof] = value }
        opts.on("--yes") { values[:execute] = true }
      end.parse!(args)
      validate_reproduction_options(values, args)
      values
    end

    def self.validate_reproduction_options(values, args)
      raise Error, "unexpected arguments: #{args.join(" ")}" unless args.empty?

      inputs = [values[:directory], values[:record]].compact
      raise Error, "choose exactly one reproduction input" unless inputs.size == 1
      raise Error, "--head requires --record" if values[:head] && !values[:record]
      return unless values[:record]

      ReproductionRecordLocator.new(
        values[:record], head: values[:head]
      ).call
      return unless values[:execute] && !values[:record]

      raise Error, "--yes is only valid with --record"
    end
  end
end
