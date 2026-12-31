# frozen_string_literal: true

require "open3"
require "tempfile"
require "yaml"

module AcceptanceKit
  UpgradeFileChange = Struct.new(
    :relative_path, :path, :original, :updated, :summary,
    keyword_init: true
  )

  ActionRelease = Struct.new(:version, :revision, keyword_init: true)

  class UpgradeTransaction
    def initialize(root)
      @root = File.expand_path(root)
    end

    def apply(changes)
      changes = changes.compact
      return no_changes if changes.empty?

      changes.each { |change| verify(change) }
      preview(changes)
      apply_files(changes)
      changes.each { |change| puts "Updated #{change.relative_path}" }
      0
    end

    private

    def no_changes
      puts "No updates available."
      0
    end

    def verify(change)
      raise Error, "refusing symlink: #{change.relative_path}" if
        File.symlink?(change.path)

      output, error, status = Open3.capture3(
        "git", "-C", @root, "status", "--porcelain",
        "--untracked-files=all", "--", change.relative_path
      )
      raise Error, "cannot inspect #{change.relative_path}: #{error.strip}" unless
        status.success?
      raise Error, "local changes in #{change.relative_path}" unless
        output.empty?
      raise Error, "#{change.relative_path} changed during upgrade" unless
        File.binread(change.path) == change.original
    end

    def preview(changes)
      puts "Upgrade preview:"
      changes.each do |change|
        puts "  #{change.relative_path}"
        change.summary.each_line { |line| puts "    #{line.strip}" }
      end
    end

    def apply_files(changes)
      staged = changes.map { |change| stage(change) }
      applied = []
      begin
        staged.each do |temporary, change|
          File.rename(temporary.path, change.path)
          applied << change
        end
      rescue StandardError => e
        rollback(applied)
        raise Error, "upgrade failed: #{e.message}"
      ensure
        staged.each { |temporary, _| temporary.close! } # rubocop:disable Style/HashEachMethods -- staged is an Array of pairs
      end
    end

    def stage(change)
      mode = File.stat(change.path).mode & 0o777
      temporary = Tempfile.new(
        [".acceptance-kit-upgrade-", ".tmp"],
        File.dirname(change.path)
      )
      temporary.binmode
      temporary.write(change.updated)
      temporary.flush
      temporary.fsync
      File.chmod(mode, temporary.path)
      temporary.close
      [temporary, change]
    rescue StandardError
      temporary&.close!
      raise
    end

    def rollback(changes)
      changes.reverse_each do |change|
        mode = File.stat(change.path).mode & 0o777
        Tempfile.create(
          [".acceptance-kit-rollback-", ".tmp"],
          File.dirname(change.path)
        ) do |file|
          file.binmode
          file.write(change.original)
          file.flush
          file.fsync
          File.chmod(mode, file.path)
          File.rename(file.path, change.path)
        end
      end
    end
  end

  class ActionRevisionResolver
    VERSION = /\Av?(\d+)\.(\d+)\.(\d+)\z/

    def resolve(repository, major)
      url = if repository.include?("://") || repository.start_with?("/")
              repository
            else
              "https://github.com/#{repository}.git"
            end
      output, error, status = Open3.capture3("git", "ls-remote", "--tags", url)
      raise Error, "cannot list tags for #{repository}: #{error.strip}" unless
        status.success?

      refs = output.each_line.to_h do |line|
        sha, name = line.strip.split("\t", 2)
        [name, sha]
      end
      versions = refs.keys.filter_map do |name|
        next unless name.start_with?("refs/tags/")
        next if name.end_with?("^{}")

        tag = name.delete_prefix("refs/tags/")
        match = VERSION.match(tag)
        next unless match && match[1].to_i == major

        [match.captures.map(&:to_i), tag, name]
      end
      selected = versions.max_by { |numbers, _tag, _ref| numbers }
      raise Error, "no stable release for #{repository} major #{major}" unless
        selected

      _numbers, tag, ref = selected
      revision = refs["#{ref}^{}"] || refs.fetch(ref)
      Validation.revision(revision, "resolved Action revision")
      ActionRelease.new(version: tag, revision: revision)
    end
  end

  class ActionUpgrader
    WORKFLOW_GLOB = ".github/workflows/**/*.{yml,yaml}"

    def initialize(root: Dir.pwd, resolver: ActionRevisionResolver.new)
      @root = File.expand_path(root)
      @resolver = resolver
    end

    def prepare
      workflow_paths.map { |path| prepare_file(path) }.compact
    end

    def call
      UpgradeTransaction.new(@root).apply(prepare)
    end

    private

    def workflow_paths
      Dir.glob(File.join(@root, WORKFLOW_GLOB)).select do |path|
        File.file?(path)
      end
    end

    def prepare_file(path)
      raise Error, "workflow must not be a symlink: #{path}" if
        File.symlink?(path)

      original = File.binread(path).force_encoding(Encoding::UTF_8)
      raise Error, "workflow is not valid UTF-8: #{path}" unless
        original.valid_encoding?

      nodes = action_nodes(Psych.parse(original)&.root)
      return if nodes.empty?

      lines = original.lines
      edits = nodes.map do |node|
        line = lines.fetch(node.start_line)
        reference = parse_reference(node.value, line, node.end_column)
        next unless reference

        release = @resolver.resolve(
          reference.fetch(:repository), reference.fetch(:major)
        )
        new_value = "#{reference.fetch(:path)}@#{release.revision}"
        updated = rewrite_line(line, node, new_value, release.version)
        [node.start_line, updated, reference, release]
      end.compact
      return if edits.empty?

      duplicate_lines = edits.group_by(&:first).select do |_number, items|
        items.size > 1
      end
      raise Error, "multiple action references on one YAML line" unless
        duplicate_lines.empty?

      edits.each { |number, updated, _reference, _release| lines[number] = updated }
      updated = lines.join
      Psych.parse(updated)
      summary = edits.map do |_number, _line, reference, release|
        "#{reference.fetch(:path)}@#{reference.fetch(:ref)} -> #{release.version} (#{release.revision})"
      end.join("\n")

      relative = Pathname.new(path).relative_path_from(
        Pathname.new(@root)
      ).to_s
      UpgradeFileChange.new(
        relative_path: relative,
        path: path,
        original: original,
        updated: updated,
        summary: summary
      )
    rescue Psych::Exception => e
      raise Error, "invalid workflow YAML #{path}: #{e.message}"
    end

    def action_nodes(root)
      jobs = mapping_value(root, "jobs")
      return [] unless jobs.is_a?(Psych::Nodes::Mapping)

      jobs.children.each_slice(2).flat_map do |_name, job|
        steps = mapping_value(job, "steps")
        next [] unless steps.is_a?(Psych::Nodes::Sequence)

        steps.children.filter_map do |step|
          node = mapping_value(step, "uses")
          node if node.is_a?(Psych::Nodes::Scalar)
        end
      end
    end

    def mapping_value(mapping, name)
      return unless mapping.is_a?(Psych::Nodes::Mapping)

      pairs = mapping.children.each_slice(2).select do |key, _value|
        key.is_a?(Psych::Nodes::Scalar) && key.value == name
      end
      raise Error, "duplicate workflow field: #{name}" if pairs.size > 1

      pairs.first&.last
    end

    def parse_reference(value, line, end_column)
      return if value.start_with?("./", "docker://", "${{")

      match = value.match(
        %r{\A(?<path>[A-Za-z0-9_.-]+(?:/[A-Za-z0-9_.-]+)+)@(?<ref>[^ \t]+)\z}
      )
      raise Error, "unsupported Action reference: #{value}" unless match

      segments = match[:path].split("/")
      repository = Validation.repository(
        segments.take(2).join("/"), "GitHub Action repository"
      )
      comment = line.byteslice(end_column..-1).to_s
      ref = match[:ref]
      major = action_major(ref, comment, value)
      { path: match[:path], repository: repository, ref: ref, major: major }
    end

    def action_major(ref, comment, value)
      match = if ref.match?(Validation::SHA)
                comment.match(/#\s*v?(\d+)\.\d+\.\d+\b/)
              else
                ref.match(/\Av?(\d+)(?:\.\d+)?(?:\.\d+)?\z/)
              end
      raise Error, "cannot infer Action major for #{value}; add a version comment" unless
        match

      match[1].to_i
    end

    def rewrite_line(line, node, value, version)
      raw = line.byteslice(
        node.start_column, node.end_column - node.start_column
      )
      scalar = if raw.start_with?('"')
                 %("#{value}")
               elsif raw.start_with?("'")
                 "'#{value}'"
               else
                 value
               end
      suffix = line.byteslice(node.end_column..-1).to_s
      newline = suffix[/\r?\n\z/].to_s
      tail = suffix.byteslice(0, suffix.bytesize - newline.bytesize)
      spacing = tail[/\A[ \t]*/].to_s
      comment = tail.byteslice(spacing.bytesize..-1).to_s
      if comment.start_with?("#")
        current = comment.match(/\A#\s*v?\d+\.\d+\.\d+\b/)
        comment = if current
                    comment.sub(current[0], "# #{version}")
                  else
                    "# #{version}; #{comment.sub(/\A#\s*/, "")}"
                  end
        suffix = "#{spacing}#{comment}#{newline}"
      else
        suffix = " # #{version}#{newline}"
      end
      line.byteslice(0, node.start_column) + scalar + suffix
    end
  end

  class UpgradeCoordinator
    def initialize(target:, manifest: ".acceptance-kit.yml",
                   repository: "ch1c0t/acceptance-kit", root: Dir.pwd, mode: :both,
                   kit_resolver: KitRevisionResolver,
                   action_resolver: ActionRevisionResolver.new)
      @target = target
      @manifest = manifest
      @repository = repository
      @root = root
      @mode = mode
      @kit_resolver = kit_resolver
      @action_resolver = action_resolver
    end

    def call
      changes = []
      if @mode != :actions
        change = KitUpgrader.new(
          target: @target, manifest: @manifest, repository: @repository,
          root: @root, resolver: @kit_resolver
        ).prepare
        changes << change if change
      end
      if @mode != :kit
        changes.concat ActionUpgrader.new(
          root: @root, resolver: @action_resolver
        ).prepare
      end
      UpgradeTransaction.new(@root).apply(changes)
    end
  end
end
