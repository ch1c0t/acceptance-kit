# frozen_string_literal: true

require "digest"
require "fileutils"
require "json"
require "open3"
require "tmpdir"
require "uri"

module AcceptanceKit
  # Captures every pinned Git input needed to replay a RED proof offline.
  class SourceArchive
    ARCHIVE_SCHEMA = "acceptance.red.sources.v1"
    KIT_REPOSITORY = "ch1c0t/acceptance-kit"

    def initialize(root:, kit_root:, manifest:, evidence:, output:,
                   repository_cache: RepositoryCache.new)
      @root = File.expand_path(root)
      @kit_root = File.expand_path(kit_root)
      @manifest = manifest
      @evidence = evidence
      @output = File.expand_path(output)
      @cache = repository_cache
    end

    def call
      validate_inputs
      evidence = Evidence.load(@evidence)
      manifest = Manifest.load(@manifest)
      FileUtils.mkdir_p(File.dirname(@output))
      Dir.mktmpdir("acceptance-sources-") do |directory|
        records = definitions(manifest, evidence).map do |source|
          archive_source(source, directory)
        end
        write_index(directory, records)
        write_deterministic_archive(directory)
      end
      attach_digest
      @output
    end

    private

    def validate_inputs
      root = File.realpath(@root)
      [@manifest, @evidence, @output].each do |path|
        parent = prospective_parent(path)
        valid = parent == root || parent.start_with?(root + File::SEPARATOR)
        raise Error, "archive path escapes the suite workspace" unless valid
      end
      regular_file!(@manifest, "manifest")
      regular_file!(@evidence, "evidence")
      generated = %w[
        acceptance.red-reproduce.rb
        acceptance.red-reproduction.json
      ].map { |name| File.join(File.dirname(@evidence), name) }
      protected = [@manifest, @evidence, *generated].map do |path|
        File.expand_path(path)
      end
      raise Error, "source archive output conflicts with proof input" if
        protected.include?(@output)
      raise Error, "source archive output is a symlink" if File.symlink?(@output)
    end

    def prospective_parent(path)
      parent = File.dirname(File.expand_path(path))
      missing = []
      until File.exist?(parent) || File.symlink?(parent)
        missing.unshift(File.basename(parent))
        parent = File.dirname(parent)
      end
      File.join(File.realpath(parent), *missing)
    end

    def regular_file!(path, name)
      valid = File.file?(path) && !File.symlink?(path)
      raise Error, "missing or unsafe #{name} file" unless valid
    end

    def definitions(manifest, evidence)
      suite = evidence.fetch("suite")
      kit = evidence.fetch("run").fetch("kit_revision")
      validate_checkouts(suite, kit, manifest)
      sources = [
        source("suites", suite.fetch("repository"),
               github_url(suite.fetch("repository")), @root,
               [suite.fetch("base_revision"), suite.fetch("revision")]),
        source("kit", KIT_REPOSITORY, github_url(KIT_REPOSITORY),
               @kit_root, [kit])
      ]
      targets = manifest.fetch("proofs").to_h do |proof|
        [proof.fetch("id"), proof.fetch("known_bad")]
      end
      groups = evidence.fetch("proofs").group_by do |proof|
        target = targets.fetch(proof.fetch("id"))
        known_bad = proof.fetch("known_bad")
        valid = target.fetch("repository") == known_bad.fetch("repository")
        valid &&= target.fetch("revision") == known_bad.fetch("revision")
        raise Error, "known-bad source pins differ from evidence" unless valid
        repository = target.fetch("repository")
        url = target.fetch("clone_url", github_url(repository))
        format = object_format(proof.fetch("known_bad").fetch("revision"))
        [repository, url, format]
      end
      groups.each do |(repository, url, _format), proofs|
        revisions = proofs.map do |proof|
          proof.fetch("known_bad").fetch("revision")
        end
        sources << source(
          "implementations", repository, url, cache_path(url, revisions.first),
          revisions, true
        )
      end
      sources
    end

    def validate_checkouts(suite, kit, manifest)
      suite_repository = manifest.fetch("suite").fetch("repository")
      kit_revision = manifest.fetch("acceptance_kit").fetch("revision")
      raise Error, "suite repository differs from manifest" unless
        suite.fetch("repository") == suite_repository
      raise Error, "Kit revision differs from manifest" unless kit == kit_revision
      verify_checkout(@root, suite.fetch("revision"))
      verify_checkout(@kit_root, kit)
    end

    def verify_checkout(path, revision)
      actual = run("git", "-C", path, "rev-parse", "HEAD").strip
      raise Error, "checked-out source revision differs" unless actual == revision
    end

    def source(role, repository, url, path, revisions, bare = false)
      url = validate_archive_url(url)
      formats = revisions.map { |revision| object_format(revision) }.uniq
      raise Error, "source revisions use different Git formats" unless
        formats.one?

      {
        "role" => role, "repository" => repository, "url" => url,
        "path" => path, "revisions" => revisions.uniq,
        "object_format" => formats.first, "bare" => bare
      }
    end

    def cache_path(url, revision)
      url = validate_archive_url(url)
      @cache.repository_path("implementations", url, object_format(revision))
    end

    def github_url(repository)
      "https://github.com/#{repository}.git"
    end

    def validate_archive_url(value)
      uri = URI.parse(value)
      valid = %w[https ssh].include?(uri.scheme) && uri.host
      valid &&= uri.query.nil? && uri.fragment.nil?
      valid &&= uri.password.nil?
      valid &&= uri.user.nil? || (uri.scheme == "ssh" && uri.user == "git")
      raise Error, "source URL contains unsupported credentials or parameters" unless valid

      value
    rescue URI::InvalidURIError
      raise Error, "source URL is invalid"
    end

    def object_format(revision)
      revision.length == 64 ? "sha256" : "sha1"
    end

    def archive_source(source, directory)
      path = source.fetch("path")
      raise Error, "source repository is missing: #{path}" unless
        File.directory?(path) && !File.symlink?(path)

      bundle = bundle_path(directory, source)
      FileUtils.mkdir_p(File.dirname(bundle))
      refs = source.fetch("revisions").map do |revision|
        ref = "refs/acceptance-kit/source-archive/#{revision}"
        git(source, "cat-file", "-e", "#{revision}^{commit}")
        git(source, "update-ref", ref, revision)
        ref
      end
      git(source, "bundle", "create", bundle, *refs)
      git(source, "bundle", "verify", bundle)
      source.slice("role", "repository", "url", "object_format",
                   "revisions").merge("bundle" => relative_bundle(source))
    end

    def bundle_path(directory, source)
      File.join(directory, relative_bundle(source))
    end

    def relative_bundle(source)
      role = source.fetch("role")
      digest = Digest::SHA256.hexdigest(source.fetch("url"))[0, 20]
      "#{role}/#{digest}.bundle"
    end

    def git(source, *args)
      prefix = source.fetch("bare") ? ["--git-dir=#{source.fetch("path")}"] :
                                      ["-C", source.fetch("path")]
      run("git", *prefix, *args)
    end

    def write_index(directory, records)
      index = { "schema" => ARCHIVE_SCHEMA, "sources" => records }
      File.write(File.join(directory, "sources.json"),
                 "#{JSON.pretty_generate(index)}\n")
    end

    def write_deterministic_archive(directory)
      tar = File.join(directory, "archive.tar")
      run("tar", "--sort=name", "--mtime=@0", "--owner=0", "--group=0",
          "--numeric-owner", "-cf", tar, "-C", directory, ".")
      FileUtils.rm_f(@output)
      raise Error, "gzip failed" unless
        system("gzip", "-n", "-c", tar, out: @output)
    end

    def attach_digest
      script = File.join(File.dirname(@evidence), "acceptance.red-reproduce.rb")
      metadata = File.join(File.dirname(@evidence),
                           "acceptance.red-reproduction.json")
      regular_file!(script, "reproduction script")
      regular_file!(metadata, "reproduction metadata")
      regular_file!(@output, "source archive")

      digest = Digest::SHA256.file(@output).hexdigest
      source = pin_script(File.read(script), digest)
      File.write(script, source)
      data = JSON.parse(File.read(metadata))
      data["source_archive_sha256"] = digest
      data["script_sha256"] = Digest::SHA256.file(script).hexdigest
      File.write(metadata, "#{JSON.pretty_generate(data)}\n")
    rescue JSON::ParserError => e
      raise Error, "invalid reproduction metadata: #{e.message}"
    end

    def pin_script(source, digest)
      match = source.match(/^SOURCE_ARCHIVE_SHA256 = (nil|"([0-9a-f]{64})")$/)
      raise Error, "reproduction script archive pin is missing" unless match
      if match[2] && match[2] != digest
        raise Error, "reproduction script source archive pin differs"
      end
      return source if match[2] == digest

      source.sub(match[0], "SOURCE_ARCHIVE_SHA256 = \"#{digest}\"")
    end

    def run(*args)
      output, error, status = Open3.capture3(*args)
      return output if status.success?

      raise Error, "#{args.first} failed\n#{(output + error).lines.last(12).join}"
    end
  end
end
