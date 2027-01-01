# frozen_string_literal: true

require "optparse"

module AcceptanceKit
  # Validates and replays a downloaded RED proof artifact.
  module CLI
    def self.reproduce(args)
      values = reproduction_options(args)
      ReproductionBundle.new(values[:directory], values[:proof]).call
    rescue Error, OptionParser::ParseError, SystemCallError, KeyError => e
      warn "RED reproduction failed: #{e.message}"
      1
    end

    def self.reproduction_options(args)
      values = { proof: nil }
      OptionParser.new do |opts|
        opts.banner = "usage: acceptance-kit reproduce --artifact-dir PATH [--proof ID]"
        opts.on("--artifact-dir PATH") { |value| values[:directory] = value }
        opts.on("--proof ID") { |value| values[:proof] = value }
      end.parse!(args)
      raise Error, "unexpected arguments: #{args.join(" ")}" unless args.empty?
      raise Error, "missing --artifact-dir" unless values[:directory]

      values
    end
  end
end
