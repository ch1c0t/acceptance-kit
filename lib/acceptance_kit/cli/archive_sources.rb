# frozen_string_literal: true

require "optparse"

module AcceptanceKit
  # Creates pinned Git bundles for every repository used by a RED proof.
  module CLI
    def self.archive_sources(args)
      archive = SourceArchive.new(archive_options(args)).call
      puts "SOURCE ARCHIVE: #{archive}"
      0
    rescue Error, OptionParser::ParseError, SystemCallError, KeyError => e
      warn "Source archive failed: #{e.message}"
      1
    end

    def self.archive_options(args)
      values = ArchiveSourcesOptions.parse(args)
      root = File.expand_path(values.fetch(:root))
      SourceArchiveOptions.new(
        root: root,
        kit_root: File.expand_path(values.fetch(:kit_root), root),
        manifest: File.expand_path(values.fetch(:manifest), root),
        evidence: File.expand_path(values.fetch(:evidence), root),
        output: File.expand_path(values.fetch(:output), root)
      )
    end
  end
end
