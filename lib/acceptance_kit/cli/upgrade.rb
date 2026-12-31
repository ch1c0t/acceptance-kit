require "open3"
require "optparse"
require "tempfile"
require "tmpdir"
require "yaml"

module AcceptanceKit
  class KitRevisionResolver
    def self.resolve(url, target)
      return fetch_commit(url, target) if target.match?(Validation::SHA)

      refs = remote_refs(url)
      names = target.start_with?("refs/") ? [target] : [
        "refs/heads/#{target}", "refs/tags/#{target}"
      ]
      matches = names.select { |name| refs.key?(name) }
      raise Error, "unknown Acceptance Kit ref: #{target}" if matches.empty?
      raise Error, "ambiguous ref; use refs/heads/ or refs/tags/" if
        matches.size > 1

      name = matches.first
      refs["#{name}^{}"] || refs.fetch(name)
    end

    def self.remote_refs(url)
      output, error, status = Open3.capture3(
        "git", "ls-remote", url
      )
      raise Error, "git ls-remote failed: #{error.strip}" unless status.success?
      output.each_line.to_h do |line|
        sha, name = line.strip.split("\t", 2)
        [name, sha]
      end
    end

    def self.fetch_commit(url, sha)
      format = sha.size == 64 ? "sha256" : "sha1"
      Dir.mktmpdir("acceptance-kit-upgrade") do |directory|
        _, error, status = Open3.capture3(
          "git", "init", "--quiet", "--bare",
          "--object-format=#{format}", directory
        )
        raise Error, "git init failed: #{error.strip}" unless status.success?
        _, error, status = Open3.capture3(
          "git", "-C", directory, "fetch", "--quiet", "--depth=1",
          "--no-tags", url, sha
        )
        raise Error, "cannot fetch commit #{sha}: #{error.strip}" unless
          status.success?
        output, error, status = Open3.capture3(
          "git", "-C", directory, "rev-parse", "--verify",
          "FETCH_HEAD^{commit}"
        )
        raise Error, "cannot resolve commit #{sha}: #{error.strip}" unless
          status.success?
        resolved = output.strip
        Validation.revision(resolved, "resolved Acceptance Kit revision")
        raise Error, "resolved commit does not match #{sha}" unless
          resolved == sha
        resolved
      end
    end
    private_class_method :remote_refs, :fetch_commit
  end

  class KitUpgrader
    def initialize(target:, manifest: ".acceptance-kit.yml",
      repository: "ch1c0t/acceptance-kit", root: Dir.pwd,
      resolver: KitRevisionResolver)
      @target = target
      @manifest = manifest
      @repository = Validation.repository(repository, "Kit repository")
      @root = root
      @resolver = resolver
    end

    def call
      ensure_clean!
      path = File.expand_path(@manifest, @root)
      raise Error, "manifest must not be a symlink" if File.symlink?(path)
      original = File.binread(path).force_encoding(Encoding::UTF_8)
      data = validate_source(original)
      current = data.fetch("acceptance_kit").fetch("revision")
      url = "https://github.com/#{@repository}.git"
      revision = @resolver.resolve(url, @target)
      Validation.revision(revision, "resolved Acceptance Kit revision")
      return unchanged(current) if current == revision

      updated = replace_revision(original, revision, current)
      validate_source(updated)
      ensure_clean!
      raise Error, "manifest changed during upgrade" unless
        File.binread(path).force_encoding(Encoding::UTF_8) == original
      write_atomically(path, updated)
      puts "Updated #{@manifest}: #{current} -> #{revision}"
      0
    end

    private

    def ensure_clean!
      output, error, status = Open3.capture3(
        "git", "-C", @root, "status", "--porcelain",
        "--untracked-files=all", "--", @manifest
      )
      raise Error, "cannot inspect manifest status: #{error.strip}" unless
        status.success?
      raise Error, "manifest has local changes; commit or stash them first" unless
        output.empty?
    end

    def validate_source(source)
      raise Error, "manifest is not valid UTF-8" unless source.valid_encoding?
      data = YAML.safe_load(source, aliases: false)
      Manifest.validate(data)
    rescue Psych::Exception => error
      raise Error, "invalid manifest YAML: #{error.message}"
    end

    def replace_revision(source, revision, current)
      document = Psych.parse(source)
      kit = mapping_value(document&.root, "acceptance_kit")
      node = mapping_value(kit, "revision")
      unless node.is_a?(Psych::Nodes::Scalar) && node.value == current
        raise Error, "cannot safely locate acceptance_kit.revision"
      end
      unless node.start_line == node.end_line
        raise Error, "Acceptance Kit revision must be on one line"
      end
      first = byte_offset(source, node.start_line, node.start_column)
      last = byte_offset(source, node.end_line, node.end_column)
      source.byteslice(0, first) + revision +
        source.byteslice(last, source.bytesize - last)
    end

    def mapping_value(mapping, name)
      unless mapping.is_a?(Psych::Nodes::Mapping)
        raise Error, "manifest #{name} must be a mapping"
      end
      pairs = mapping.children.each_slice(2).select do |key, _value|
        key.is_a?(Psych::Nodes::Scalar) && key.value == name
      end
      raise Error, "expected one #{name} field" unless pairs.size == 1
      pairs.first.last
    end

    def byte_offset(source, line, column)
      source.lines.take(line).sum(&:bytesize) + column
    end

    def unchanged(revision)
      puts "Already using Acceptance Kit revision #{revision}"
      0
    end

    def write_atomically(path, source)
      mode = File.stat(path).mode & 0o777
      Tempfile.create([".acceptance-kit-", ".tmp"], File.dirname(path)) do |file|
        file.binmode
        file.write(source)
        file.flush
        file.fsync
        File.chmod(mode, file.path)
        File.rename(file.path, path)
      end
    end
  end

  module CLI
    def self.upgrade(args)
      values = {manifest: ".acceptance-kit.yml",
        repository: "ch1c0t/acceptance-kit"}
      parser = OptionParser.new do |opts|
        opts.banner = "usage: acceptance-kit upgrade --to REF"
        opts.on("--to REF") { |value| values[:target] = value }
        opts.on("--manifest PATH") { |value| values[:manifest] = value }
        opts.on("--repository OWNER/REPO") do |value|
          values[:repository] = value
        end
      end
      parser.parse!(args)
      raise Error, "unexpected arguments: #{args.join(" ")}" unless args.empty?
      raise Error, "missing --to REF" unless values[:target]
      KitUpgrader.new(**values).call
    rescue Error, OptionParser::ParseError, SystemCallError => error
      warn "Acceptance Kit upgrade failed: #{error.message}"
      1
    end
  end
end
