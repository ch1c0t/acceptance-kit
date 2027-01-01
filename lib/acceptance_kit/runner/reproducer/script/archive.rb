# frozen_string_literal: true

module AcceptanceKit
  # Seeds repository caches from a digest-pinned source archive.
  class ReproductionSourceArchive
    SCHEMA = "acceptance.red.sources.v1"

    def initialize(config, cache_home, digest)
      @config = config
      @cache_home = cache_home
      @digest = digest
    end

    def call
      return false unless @digest

      archive_path = source_path
      verify_digest(archive_path)
      import_sources(archive_path)
      true
    end

    private

    def source_path
      requested = ENV["ACCEPTANCE_REPRODUCE_SOURCE_ARCHIVE"]
      return File.expand_path(requested) if requested && !requested.empty?
      File.join(File.dirname($PROGRAM_NAME),
                "acceptance.red-source-archive.tar.gz")
    end

    def verify_digest(path)
      valid = File.file?(path) && !File.symlink?(path)
      valid &&= Digest::SHA256.file(path).hexdigest == @digest
      raise Error, "pinned source archive is missing or differs" unless valid
    end

    def import_sources(path)
      Dir.mktmpdir("acceptance-sources-") do |directory|
        extract(path, directory)
        index = read_index(directory)
        verify_pins(index)
        cache = ReproductionSourceCache.new(@cache_home)
        index.fetch("sources").each { |source| cache.seed(source, directory) }
      end
    end

    def extract(path, directory)
      output, error, status = Open3.capture3(
        "tar", "-xzf", path, "-C", directory
      )
      return if status.success?
      raise Error, "source archive extraction failed: #{(output + error).strip}"
    end

    def read_index(directory)
      data = JSON.parse(File.read(File.join(directory, "sources.json")))
      raise Error, "unsupported source archive schema" unless
        data.fetch("schema") == SCHEMA
      Validation.array(data.fetch("sources"), "source archives", minimum: 2)
      data
    rescue JSON::ParserError, KeyError => e
      raise Error, "invalid source archive index: #{e.message}"
    end

    def verify_pins(index)
      sources = index.fetch("sources")
      verify_suite(sources.find { |item| item["role"] == "suites" })
      verify_kit(sources.find { |item| item["role"] == "kit" })
    end

    def verify_suite(source)
      revisions = [@config.fetch("base_sha"), @config.fetch("head_sha")]
      verify_source(source, @config.fetch("suite_repository"),
                    @config.fetch("suite_url"), revisions)
    end

    def verify_kit(source)
      verify_source(source, "ch1c0t/acceptance-kit",
                    @config.fetch("kit_url"), [@config.fetch("kit_sha")])
    end

    def verify_source(source, repository, url, revisions)
      valid = source && source["repository"] == repository &&
              source["url"] == url &&
              (revisions - source.fetch("revisions")).empty?
      raise Error, "source archive revisions differ from reproducer" unless valid
    end
  end
end
