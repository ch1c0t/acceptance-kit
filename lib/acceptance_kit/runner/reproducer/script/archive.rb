# frozen_string_literal: true

module AcceptanceKit
  # Seeds the normal repository cache from a digest-pinned source archive.
  class ReproductionSourceArchive
    SCHEMA = "acceptance.red.sources.v1"
    ROLES = %w[suites kit implementations].freeze

    def initialize(config, cache_home, digest)
      @config = config
      @cache_home = cache_home
      @digest = digest
    end

    def call
      return false unless @digest

      path = archive_path
      verify_digest(path)
      Dir.mktmpdir("acceptance-sources-") do |directory|
        extract(path, directory)
        index = read_index(directory)
        verify_pins(index)
        index.fetch("sources").each { |source| seed(source, directory) }
      end
      true
    end

    private

    def archive_path
      requested = ENV["ACCEPTANCE_REPRODUCE_SOURCE_ARCHIVE"]
      return File.expand_path(requested) if requested && !requested.empty?

      File.join(File.dirname($PROGRAM_NAME),
                "acceptance.red-source-archive.tar.gz")
    end

    def verify_digest(path)
      valid = File.file?(path) &&
              Digest::SHA256.file(path).hexdigest == @digest
      raise Error, "pinned source archive is missing or differs" unless valid
    end

    def extract(path, directory)
      output, error, status = Open3.capture3(
        "tar", "-xzf", path, "-C", directory
      )
      return if status.success?

      raise Error, "source archive extraction failed: #{(output + error).strip}"
    end

    def read_index(directory)
      path = File.join(directory, "sources.json")
      data = JSON.parse(File.read(path))
      raise Error, "unsupported source archive schema" unless
        data.fetch("schema") == SCHEMA
      Validation.array(data.fetch("sources"), "source archives", minimum: 2)
      data
    rescue JSON::ParserError, KeyError => e
      raise Error, "invalid source archive index: #{e.message}"
    end

    def verify_pins(index)
      sources = index.fetch("sources")
      suite = sources.find { |item| item["role"] == "suites" }
      kit = sources.find { |item| item["role"] == "kit" }
      verify_source(suite, @config.fetch("suite_repository"),
                    @config.fetch("suite_url"),
                    [@config.fetch("base_sha"), @config.fetch("head_sha")])
      verify_source(kit, "ch1c0t/acceptance-kit",
                    @config.fetch("kit_url"), [@config.fetch("kit_sha")])
    end

    def verify_source(source, repository, url, revisions)
      valid = source && source["repository"] == repository &&
              source["url"] == url &&
              (revisions - source.fetch("revisions")).empty?
      raise Error, "source archive revisions differ from reproducer" unless valid
    end

    def seed(source, directory)
      role = source.fetch("role")
      raise Error, "invalid source archive role" unless ROLES.include?(role)

      url = Validation.string(source.fetch("url"), "source URL")
      format = source.fetch("object_format")
      raise Error, "invalid source archive format" unless
        %w[sha1 sha256].include?(format)
      revisions = Validation.array(source.fetch("revisions"), "revisions",
                                   minimum: 1)
      revisions.each do |revision|
        Validation.revision(revision, "source revision")
        size = format == "sha1" ? 40 : 64
        raise Error, "source object format differs" unless revision.size == size
      end
      bundle = bundle_path(directory, source.fetch("bundle"))
      cache = RepositoryCache.new(cache_root: @cache_home)
      repository = cache.repository_path(role, url, format)
      prepare_repository(repository, url, format)
      fetch_bundle(repository, bundle, revisions)
    end

    def bundle_path(directory, relative)
      valid = relative.is_a?(String) && !relative.start_with?("/")
      valid &&= !relative.split("/").include?("..")
      raise Error, "invalid bundle path" unless valid
      path = File.expand_path(relative, directory)
      valid = path.start_with?(File.expand_path(directory) + File::SEPARATOR)
      valid &&= File.file?(path) && !File.symlink?(path)
      raise Error, "missing or unsafe source bundle" unless valid

      path
    end

    def prepare_repository(path, url, format)
      if File.exist?(path) || File.symlink?(path)
        valid = File.directory?(path) && !File.symlink?(path)
        raise Error, "invalid source cache repository" unless valid
        actual = git("--git-dir=#{path}", "remote", "get-url", "origin")
        raise Error, "source cache remote differs" unless actual == url
        return
      end

      FileUtils.mkdir_p(File.dirname(path))
      git("init", "--bare", "--object-format=#{format}", path)
      git("--git-dir=#{path}", "remote", "add", "origin", url)
    end

    def fetch_bundle(repository, bundle, revisions)
      refspec = "+refs/acceptance-kit/source-archive/*:" \
                "refs/acceptance-kit/source-archive/*"
      git("--git-dir=#{repository}", "fetch", "--no-tags", bundle, refspec)
      revisions.each do |revision|
        git("--git-dir=#{repository}", "cat-file", "-e",
            "#{revision}^{commit}")
        git("--git-dir=#{repository}", "update-ref",
            "refs/acceptance-kit/revisions/#{revision}", revision)
      end
    end

    def git(*args)
      output, error, status = Open3.capture3("git", *args)
      return output.strip if status.success?

      raise Error, "git #{args.join(" ")} failed\n#{(output + error).strip}"
    end
  end
end
