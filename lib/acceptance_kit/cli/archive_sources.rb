# frozen_string_literal: true

require "optparse"

module AcceptanceKit
  # Creates pinned Git bundles for every repository used by a RED proof.
  module CLI
    def self.archive_sources(args)
      values = archive_source_values(args)
      root = File.expand_path(values.fetch(:root))
      archive = SourceArchive.new(
        root: root,
        kit_root: File.expand_path(values.fetch(:kit_root), root),
        manifest: File.expand_path(values.fetch(:manifest), root),
        evidence: File.expand_path(values.fetch(:evidence), root),
        output: File.expand_path(values.fetch(:output), root)
      ).call
      puts "SOURCE ARCHIVE: #{archive}"
      0
    rescue Error, OptionParser::ParseError, SystemCallError, KeyError => e
      warn "Source archive failed: #{e.message}"
      1
    end

    def self.archive_source_values(args)
      values = {
        root: Dir.pwd, manifest: ".acceptance-kit.yml",
        evidence: "build/acceptance.red-evidence.json",
        output: "build/acceptance.red-source-archive.tar.gz"
      }
      OptionParser.new do |opts|
        opts.banner = "usage: acceptance-kit archive-sources --kit-root PATH"
        opts.on("--root PATH") { |value| values[:root] = value }
        opts.on("--kit-root PATH") { |value| values[:kit_root] = value }
        opts.on("--manifest PATH") { |value| values[:manifest] = value }
        opts.on("--evidence PATH") { |value| values[:evidence] = value }
        opts.on("--output PATH") { |value| values[:output] = value }
      end.parse!(args)
      raise Error, "unexpected arguments" unless args.empty?
      raise Error, "missing --kit-root" unless values[:kit_root]

      values
    end
  end
end
