# frozen_string_literal: true

require "open3"
require "optparse"
require "tmpdir"
require "yaml"
require_relative "upgrade_actions"

module AcceptanceKit
  # Resolves an Acceptance Kit update target to an immutable Git commit.
  class KitRevisionResolver
    def self.resolve(url, target)
      return fetch_commit(url, target) if target.match?(Validation::SHA)

      resolve_ref(remote_refs(url), target)
    end

    def self.resolve_ref(refs, target)
      names = ref_names(target)
      matches = names.select { |name| refs.key?(name) }
      raise Error, "unknown Acceptance Kit ref: #{target}" if matches.empty?
      raise Error, "ambiguous ref; use refs/heads/ or refs/tags/" if
        matches.size > 1

      name = matches.first
      refs["#{name}^{}"] || refs.fetch(name)
    end

    def self.ref_names(target)
      return [target] if target.start_with?("refs/")

      ["refs/heads/#{target}", "refs/tags/#{target}"]
    end

    def self.remote_refs(url)
      output, error, status = Open3.capture3("git", "ls-remote", url)
      raise Error, "git ls-remote failed: #{error.strip}" unless status.success?

      output.each_line.to_h do |line|
        sha, name = line.strip.split("\t", 2)
        [name, sha]
      end
    end

    def self.fetch_commit(url, sha)
      format = sha.size == 64 ? "sha256" : "sha1"
      Dir.mktmpdir("acceptance-kit-upgrade") do |directory|
        initialize_repository(directory, format)
        fetch_revision(directory, url, sha)
        resolve_fetched_commit(directory, sha)
      end
    end

    def self.initialize_repository(directory, format)
      _, error, status = Open3.capture3(
        "git", "init", "--quiet", "--bare", "--object-format=#{format}",
        directory
      )
      raise Error, "git init failed: #{error.strip}" unless status.success?
    end

    def self.fetch_revision(directory, url, sha)
      _, error, status = Open3.capture3(
        "git", "-C", directory, "fetch", "--quiet", "--depth=1",
        "--no-tags", url, sha
      )
      raise Error, "cannot fetch commit #{sha}: #{error.strip}" unless
        status.success?
    end

    def self.resolve_fetched_commit(directory, sha)
      output, error, status = Open3.capture3(
        "git", "-C", directory, "rev-parse", "--verify", "FETCH_HEAD^{commit}"
      )
      raise Error, "cannot resolve commit #{sha}: #{error.strip}" unless
        status.success?

      resolved = output.strip
      Validation.revision(resolved, "resolved Acceptance Kit revision")
      raise Error, "resolved commit does not match #{sha}" unless resolved == sha

      resolved
    end
    private_class_method :ref_names, :initialize_repository, :fetch_revision,
                         :resolve_fetched_commit
  end

  # Prepares and transactionally applies a revision update to a kit manifest.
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

    def prepare
      path = manifest_path
      original = read_source(path)
      current = current_revision(original)
      revision = resolve_revision
      change_for(path, original, current, revision)
    end

    def manifest_path
      path = File.expand_path(@manifest, @root)
      raise Error, "manifest must not be a symlink" if File.symlink?(path)

      path
    end

    def read_source(path)
      File.binread(path).force_encoding(Encoding::UTF_8)
    end

    def current_revision(source)
      validate_source(source).fetch("acceptance_kit").fetch("revision")
    end

    def resolve_revision
      url = "https://github.com/#{@repository}.git"
      revision = @resolver.resolve(url, @target)
      Validation.revision(revision, "resolved Acceptance Kit revision")
    end

    def change_for(path, original, current, revision)
      return if current == revision

      updated = replace_revision(original, revision, current)
      validate_source(updated)
      ensure_unchanged(path, original)
      file_change(path, original, updated, current, revision)
    end

    def ensure_unchanged(path, original)
      actual = read_source(path)
      raise Error, "manifest changed during upgrade" unless actual == original
    end

    def file_change(path, original, updated, current, revision)
      relative = Pathname.new(path).relative_path_from(
        Pathname.new(File.expand_path(@root))
      ).to_s
      UpgradeFileChange.new(
        relative_path: relative, path: path, original: original,
        updated: updated,
        summary: "acceptance_kit.revision: #{current} -> #{revision}"
      )
    end

    def call
      UpgradeTransaction.new(@root).apply([prepare].compact)
    end

    private

    def validate_source(source)
      raise Error, "manifest is not valid UTF-8" unless source.valid_encoding?

      data = YAML.safe_load(source, aliases: false)
      Manifest.validate(data)
    rescue Psych::Exception => e
      raise Error, "invalid manifest YAML: #{e.message}"
    end

    def replace_revision(source, revision, current)
      node = revision_node(source)
      validate_revision_node(node, current)
      first, last = revision_offsets(source, node)
      source.byteslice(0, first) + revision +
        source.byteslice(last, source.bytesize - last)
    end

    def revision_node(source)
      document = Psych.parse(source)
      kit = mapping_value(document&.root, "acceptance_kit")
      mapping_value(kit, "revision")
    end

    def validate_revision_node(node, current)
      valid = node.is_a?(Psych::Nodes::Scalar) && node.value == current
      raise Error, "cannot safely locate acceptance_kit.revision" unless valid
      raise Error, "revision must be on one line" unless
        node.start_line == node.end_line
    end

    def revision_offsets(source, node)
      [
        byte_offset(source, node.start_line, node.start_column),
        byte_offset(source, node.end_line, node.end_column)
      ]
    end

    def mapping_value(mapping, name)
      raise Error, "manifest #{name} must be a mapping" unless
        mapping.is_a?(Psych::Nodes::Mapping)

      pairs = mapping.children.each_slice(2).select do |key, _value|
        key.is_a?(Psych::Nodes::Scalar) && key.value == name
      end
      raise Error, "expected one #{name} field" unless pairs.size == 1

      pairs.first.last
    end

    def byte_offset(source, line, column)
      source.lines.take(line).sum(&:bytesize) + column
    end
  end

  # Option parsing and invocation for kit and workflow upgrades.
  module CLI
    def self.upgrade(args)
      values = upgrade_values(args)
      UpgradeCoordinator.new(UpgradeCoordinator::Options.new(**values)).call
    rescue Error, OptionParser::ParseError, SystemCallError => e
      warn "Acceptance Kit upgrade failed: #{e.message}"
      1
    end

    def self.upgrade_values(args)
      values = upgrade_defaults
      selected = []
      upgrade_parser(values, selected).parse!(args)
      validate_upgrade_arguments(args, selected, values)
    end

    def self.upgrade_defaults
      { manifest: ".acceptance-kit.yml",
        repository: "ch1c0t/acceptance-kit", mode: :both }
    end

    def self.upgrade_parser(values, selected)
      OptionParser.new do |opts|
        upgrade_options(opts, values, selected)
      end
    end

    def self.upgrade_options(opts, values, selected)
      opts.banner = "usage: acceptance-kit upgrade [--to REF] [--only-kit|--only-actions]"
      opts.on("--to REF") { |value| values[:target] = value }
      opts.on("--manifest PATH") { |value| values[:manifest] = value }
      opts.on("--repository OWNER/REPO") do |value|
        values[:repository] = value
      end
      opts.on("--only-kit") { selected << :kit }
      opts.on("--only-actions") { selected << :actions }
    end

    def self.validate_upgrade_arguments(args, selected, values)
      raise Error, "unexpected arguments: #{args.join(" ")}" unless args.empty?
      raise Error, "upgrade modes are mutually exclusive" if selected.size > 1

      values[:mode] = selected.first || :both
      missing_target(values)
      values
    end

    def self.missing_target(values)
      required = values[:mode] != :actions && !values[:target]
      raise Error, "missing --to REF" if required
    end
  end
end
