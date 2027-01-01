# frozen_string_literal: true

require "optparse"

module AcceptanceKit
  # Parses the archive-sources command options.
  class ArchiveSourcesOptions
    DEFAULTS = {
      root: Dir.pwd, manifest: ".acceptance-kit.yml",
      evidence: "build/acceptance.red-evidence.json",
      output: "build/acceptance.red-source-archive.tar.gz"
    }.freeze

    def self.parse(args)
      new(args).call
    end

    def initialize(args)
      @args = args
      @values = DEFAULTS.dup
    end

    def call
      parser.parse!(@args)
      validate_arguments
      @values
    end

    private

    def parser
      OptionParser.new do |opts|
        opts.banner = "usage: acceptance-kit archive-sources --kit-root PATH"
        options(opts)
      end
    end

    def options(opts)
      opts.on("--root PATH") { |value| @values[:root] = value }
      opts.on("--kit-root PATH") { |value| @values[:kit_root] = value }
      opts.on("--manifest PATH") { |value| @values[:manifest] = value }
      opts.on("--evidence PATH") { |value| @values[:evidence] = value }
      opts.on("--output PATH") { |value| @values[:output] = value }
    end

    def validate_arguments
      raise Error, "unexpected arguments" unless @args.empty?
      raise Error, "missing --kit-root" unless @values[:kit_root]
    end
  end
end
