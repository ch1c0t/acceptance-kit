# frozen_string_literal: true

require "digest"
require "fileutils"
require "json"
require "open3"

module AcceptanceKit
  # Writes Git bundles and a deterministic archive index.
  class SourceArchiveWriter
    ARCHIVE_SCHEMA = "acceptance.red.sources.v1"

    def call(sources, output)
      Dir.mktmpdir("acceptance-sources-") do |directory|
        records = sources.map { |source| archive_source(source, directory) }
        write_index(directory, records)
        write_tarball(directory, output)
      end
    end

    private

    def archive_source(source, directory)
      verify_repository(source)
      refs = update_refs(source)
      bundle = bundle_path(directory, source)
      FileUtils.mkdir_p(File.dirname(bundle))
      git(source, "bundle", "create", bundle, *refs)
      git(source, "bundle", "verify", bundle)
      source.slice("role", "repository", "url", "object_format",
                   "revisions").merge("bundle" => relative_bundle(source))
    end

    def verify_repository(source)
      path = source.fetch("path")
      valid = File.directory?(path) && !File.symlink?(path)
      raise Error, "source repository is missing: #{path}" unless valid
    end

    def update_refs(source)
      source.fetch("revisions").map do |revision|
        ref = "refs/acceptance-kit/source-archive/#{revision}"
        git(source, "cat-file", "-e", "#{revision}^{commit}")
        git(source, "update-ref", ref, revision)
        ref
      end
    end

    def bundle_path(directory, source)
      File.join(directory, relative_bundle(source))
    end

    def relative_bundle(source)
      digest = Digest::SHA256.hexdigest(source.fetch("url"))[0, 20]
      "#{source.fetch("role")}/#{digest}.bundle"
    end

    def git(source, *args)
      prefix = git_prefix(source)
      output, error, status = Open3.capture3("git", *prefix, *args)
      return output if status.success?

      raise Error, "git failed
#{(output + error).lines.last(12).join}"
    end

    def git_prefix(source)
      return ["--git-dir=#{source.fetch("path")}"] if source.fetch("bare")

      ["-C", source.fetch("path")]
    end

    def write_index(directory, records)
      index = { "schema" => ARCHIVE_SCHEMA, "sources" => records }
      File.write(File.join(directory, "sources.json"),
                 "#{JSON.pretty_generate(index)}
")
    end

    def write_tarball(directory, output)
      tar = "#{output}.tar"
      run("tar", "--sort=name", "--mtime=@0", "--owner=0", "--group=0",
          "--numeric-owner", "-cf", tar, "-C", directory, ".")
      FileUtils.rm_f(output)
      raise Error, "gzip failed" unless
        system("gzip", "-n", "-c", tar, out: output)
    ensure
      FileUtils.rm_f(tar) if tar
    end

    def run(*args)
      _out, error, status = Open3.capture3(*args)
      return if status.success?

      raise Error, "#{args.first} failed: #{error.lines.last(12).join}"
    end
  end
end
