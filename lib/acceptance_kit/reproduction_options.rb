# frozen_string_literal: true

require "optparse"

module AcceptanceKit
  # Parses and validates reproduction command inputs before network access.
  class ReproductionOptions
    def initialize(args)
      @args = args
    end

    def call
      values = defaults
      parse(values)
      validate(values)
      values
    end

    private

    def defaults
      { proof: nil, execute: false, head: nil }
    end

    def parse(values)
      parser(values).parse!(@args)
    end

    def parser(values)
      OptionParser.new do |opts|
        opts.banner = "usage: acceptance-kit reproduce (--record URL | --artifact-dir PATH)"
        add_input_options(opts, values)
        add_record_options(opts, values)
        add_execution_options(opts, values)
      end
    end

    def add_input_options(opts, values)
      opts.on("--artifact-dir PATH") { |value| values[:directory] = value }
      opts.on("--record URL") { |value| values[:record] = value }
    end

    def add_record_options(opts, values)
      opts.on("--head SHA") { |value| values[:head] = value }
      opts.on("--proof ID") { |value| values[:proof] = value }
    end

    def add_execution_options(opts, values)
      opts.on("--yes") { values[:execute] = true }
    end

    def validate(values)
      validate_selectors(values)
      validate_input(values)
      validate_arguments
      validate_record(values)
    end

    def validate_selectors(values)
      raise Error, "--head requires --record" if
        values[:head] && !values[:record]

      return unless values[:execute] && !values[:record]

      raise Error, "--yes is only valid with --record"
    end

    def validate_input(values)
      inputs = [values[:directory], values[:record]].compact
      raise Error, "choose exactly one reproduction input" unless inputs.size == 1
    end

    def validate_arguments
      return if @args.empty?

      raise Error, "unexpected arguments: #{@args.join(" ")}"
    end

    def validate_record(values)
      return unless values[:record]

      ReproductionRecordLocator.new(
        values[:record], head: values[:head]
      ).call
    end
  end
end
