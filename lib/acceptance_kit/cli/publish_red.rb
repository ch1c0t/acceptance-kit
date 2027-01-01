# frozen_string_literal: true

require "optparse"

module AcceptanceKit
  # Option parsing and invocation for RED proof publication.
  module CLI
    def self.publish_red(args)
      values = publication_values(args)
      api = GitHubAPI.new(token: ENV["GH_TOKEN"])
      publisher = RedPublisher.new(
        RedPublisher::Request.new(api: api, **values)
      )
      puts publisher.call
      0
    rescue Error, KeyError, OptionParser::ParseError, ArgumentError => e
      warn "RED proof publication failed: #{e.message}"
      1
    end

    def self.publication_values(args)
      values = {
        marker: RedPublisher::MARKER,
        artifact_name: RedPublisher::DEFAULT_ARTIFACT_NAME
      }
      publication_parser(values).parse!(args)
      raise Error, "unexpected arguments" unless args.empty?

      validate_publication_values(values)
      values
    end

    def self.publication_parser(values)
      OptionParser.new do |opts|
        publication_options(opts, values)
      end
    end

    def self.publication_options(opts, values)
      publication_file_options(opts, values)
      publication_source_options(opts, values)
      publication_identity_options(opts, values)
    end

    def self.publication_file_options(opts, values)
      opts.on("--evidence PATH") { |v| values[:evidence] = v }
      opts.on("--report PATH") { |v| values[:report] = v }
      opts.on("--artifact-name NAME") { |v| values[:artifact_name] = v }
      opts.on("--reproducer PATH") { |v| values[:reproducer] = v }
    end

    def self.publication_source_options(opts, values)
      opts.on("--source-archive-url URL") do |v|
        values[:source_archive_url] = v unless v.empty?
      end
      opts.on("--repository NAME") { |v| values[:repository] = v }
    end

    def self.publication_identity_options(opts, values)
      opts.on("--pull-request NUMBER") do |v|
        values[:pull_request] = Integer(v)
      end
      opts.on("--head SHA") { |v| values[:head] = v }
      opts.on("--run-id ID") { |v| values[:run_id] = v }
      opts.on("--marker TEXT") { |v| values[:marker] = v }
    end

    def self.validate_publication_values(values)
      %i[evidence report repository pull_request head run_id].each do |key|
        raise Error, "missing --#{key.to_s.tr("_", "-")}" unless
          values[key]
      end
    end
  end
end
