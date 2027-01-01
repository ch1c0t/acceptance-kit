# frozen_string_literal: true

module AcceptanceKit
  # Imports one verified bundle into the normal Git repository cache.
  class ReproductionSourceCache
    ROLES = %w[suites kit implementations].freeze

    def initialize(cache_home)
      @cache_home = cache_home
    end

    def seed(source, directory)
      role = source.fetch("role")
      raise Error, "invalid source archive role" unless ROLES.include?(role)

      url = Validation.string(source.fetch("url"), "source URL")
      format = source.fetch("object_format")
      revisions = validate_revisions(source, format)
      bundle = bundle_path(directory, source.fetch("bundle"))
      repository = cache_path(role, url, format)
      prepare_repository(repository, url, format)
      import_bundle(repository, bundle, revisions)
    end

    private

    def validate_revisions(source, format)
      raise Error, "invalid source archive format" unless
        %w[sha1 sha256].include?(format)
      revisions = Validation.array(source.fetch("revisions"), "revisions",
                                   minimum: 1)
      revisions.each { |revision| validate_revision(revision, format) }
      revisions
    end

    def validate_revision(revision, format)
      Validation.revision(revision, "source revision")
      size = format == "sha1" ? 40 : 64
      raise Error, "source object format differs" unless revision.size == size
    end

    def bundle_path(directory, relative)
      valid = relative.is_a?(String) && !relative.start_with?("/")
      valid &&= !relative.split("/").include?("..")
      raise Error, "invalid bundle path" unless valid

      path = File.expand_path(relative, directory)
      within = path.start_with?(File.expand_path(directory) + File::SEPARATOR)
      raise Error, "missing or unsafe source bundle" unless
        within && File.file?(path) && !File.symlink?(path)
      path
    end

    def cache_path(role, url, format)
      RepositoryCache.new(cache_root: @cache_home)
                     .repository_path(role, url, format)
    end

    def prepare_repository(path, url, format)
      if File.exist?(path) || File.symlink?(path)
        validate_repository(path, url)
      else
        FileUtils.mkdir_p(File.dirname(path))
        git("init", "--bare", "--object-format=#{format}", path)
        git("--git-dir=#{path}", "remote", "add", "origin", url)
      end
    end

    def validate_repository(path, url)
      valid = File.directory?(path) && !File.symlink?(path)
      raise Error, "invalid source cache repository" unless valid
      actual = git("--git-dir=#{path}", "remote", "get-url", "origin")
      raise Error, "source cache remote differs" unless actual == url
    end

    def import_bundle(repository, bundle, revisions)
      refspec = "+refs/acceptance-kit/source-archive/*:" \
                "refs/acceptance-kit/source-archive/*"
      git("--git-dir=#{repository}", "fetch", "--no-tags", bundle, refspec)
      revisions.each { |revision| retain_revision(repository, revision) }
    end

    def retain_revision(repository, revision)
      git("--git-dir=#{repository}", "cat-file", "-e", "#{revision}^{commit}")
      git("--git-dir=#{repository}", "update-ref",
          "refs/acceptance-kit/revisions/#{revision}", revision)
    end

    def git(*args)
      output, error, status = Open3.capture3("git", *args)
      return output.strip if status.success?
      raise Error, "git #{args.join(" ")} failed\n#{(output + error).strip}"
    end
  end
end
