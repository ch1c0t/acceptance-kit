# frozen_string_literal: true

require "fileutils"
require "tmpdir"
require_relative "source_archive/options"
require_relative "source_archive/paths"
require_relative "source_archive/definitions"
require_relative "source_archive/source_factory"
require_relative "source_archive/checkout"
require_relative "source_archive/writer"
require_relative "source_archive/metadata"

module AcceptanceKit
  # Captures every pinned Git input needed to replay a RED proof offline.
  class SourceArchive
    def initialize(options, repository_cache: RepositoryCache.new)
      @options = options
      @cache = repository_cache
    end

    def call
      SourceArchivePaths.new(@options).validate
      evidence = Evidence.load(@options.evidence)
      manifest = Manifest.load(@options.manifest)
      build_archive(manifest, evidence)
      SourceArchiveMetadata.new(@options.evidence, @options.output).call
      @options.output
    end

    private

    def build_archive(manifest, evidence)
      definitions = SourceArchiveDefinitions.new(@options, @cache)
      sources = definitions.call(manifest, evidence)
      FileUtils.mkdir_p(File.dirname(@options.output))
      SourceArchiveWriter.new.call(sources, @options.output)
    end
  end
end
