# frozen_string_literal: true

require "optparse"

module AcceptanceKit
  # Option parsing and invocation for RED proof publication.
  module CLI
    def self.publish_red(args)
      values = { marker: RedPublisher::MARKER }
      parser = OptionParser.new do |opts|
        opts.on("--evidence PATH") { |v| values[:evidence] = v }
        opts.on("--report PATH") { |v| values[:report] = v }
        opts.on("--repository NAME") { |v| values[:repository] = v }
        opts.on("--pull-request NUMBER") do |v|
          values[:pull_request] = Integer(v)
        end
        opts.on("--head SHA") { |v| values[:head] = v }
        opts.on("--run-id ID") { |v| values[:run_id] = v }
        opts.on("--marker TEXT") { |v| values[:marker] = v }
      end
      parser.parse!(args)
      raise Error, "unexpected arguments" unless args.empty?

      %i[evidence report repository pull_request head run_id].each do |key|
        raise Error, "missing --#{key.to_s.tr("_", "-")}" unless
          values[key]
      end
      api = GitHubAPI.new(token: ENV["GH_TOKEN"])
      publisher = RedPublisher.new(api: api, **values)
      puts publisher.call
      0
    rescue Error, KeyError, OptionParser::ParseError, ArgumentError => e
      warn "RED proof publication failed: #{e.message}"
      1
    end
  end
end
