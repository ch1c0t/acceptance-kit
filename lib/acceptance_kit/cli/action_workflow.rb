# frozen_string_literal: true

require "yaml"

module AcceptanceKit
  # Finds workflow references while preserving YAML source locations.
  class ActionWorkflowParser
    def initialize(source)
      @root = Psych.parse(source)&.root
    end

    def action_nodes
      jobs = mapping_value(@root, "jobs")
      return [] unless jobs.is_a?(Psych::Nodes::Mapping)

      jobs.children.each_slice(2).flat_map do |_name, job|
        step_nodes(job)
      end
    end

    def kit_workflow_jobs
      jobs = mapping_value(@root, "jobs")
      return [] unless jobs.is_a?(Psych::Nodes::Mapping)

      jobs.children.each_slice(2).filter_map do |_name, job|
        uses = mapping_value(job, "uses")
        next unless uses.is_a?(Psych::Nodes::Scalar)

        fallback = mapping_value(
          mapping_value(job, "with"), "fallback-kit-ref"
        )
        [uses, fallback]
      end
    end

    private

    def step_nodes(job)
      steps = mapping_value(job, "steps")
      return [] unless steps.is_a?(Psych::Nodes::Sequence)

      steps.children.filter_map do |step|
        node = mapping_value(step, "uses")
        node if node.is_a?(Psych::Nodes::Scalar)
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
  end

  # Prepares source-preserving edits for one workflow file.
  class ActionWorkflow
    def initialize(path, root)
      @path = path
      @root = File.expand_path(root)
    end

    def prepare(resolver, kit_repository:, kit_revision:)
      source = read_source
      parser = ActionWorkflowParser.new(source)
      lines = source.lines
      edits = prepare_action_edits(parser.action_nodes, lines, resolver)
      edits.concat(
        prepare_kit_edits(
          parser.kit_workflow_jobs, lines, kit_repository, kit_revision
        )
      )
      return if edits.empty?

      updated = apply_edits(lines, edits)
      Psych.parse(updated)
      file_change(source, updated, edits)
    rescue Psych::Exception => e
      raise Error, "invalid workflow YAML #{@path}: #{e.message}"
    end

    private

    def read_source
      raise Error, "workflow must not be a symlink: #{@path}" if
        File.symlink?(@path)

      source = File.binread(@path).force_encoding(Encoding::UTF_8)
      raise Error, "workflow is not valid UTF-8: #{@path}" unless
        source.valid_encoding?

      source
    end

    def prepare_action_edits(nodes, lines, resolver)
      nodes.filter_map do |node|
        line = lines.fetch(node.start_line)
        reference = ActionReference.parse(node.value, line, node.end_column)
        next unless reference

        release = resolver.resolve(reference.repository, reference.major)
        updated = reference.rewrite_line(line, node, release)
        next if updated == line

        summary = "#{reference.path}@#{reference.ref} -> " \
                  "#{release.version} (#{release.revision})"
        [node.start_line, updated, summary]
      end
    end

    def prepare_kit_edits(jobs, lines, repository, revision)
      jobs.flat_map do |uses, fallback|
        next [] unless kit_workflow_reference?(uses.value, repository)

        edits = [reference_edit(uses, lines, revision)]
        edits << fallback_edit(fallback, lines, revision) if fallback
        edits.compact
      end
    end

    def kit_workflow_reference?(value, repository)
      prefix = "#{repository}/.github/workflows/"
      return false unless value.start_with?(prefix)

      _path, separator, ref = value.rpartition("@")
      raise Error, "invalid Kit reusable workflow reference: #{value}" if
        separator.empty? || ref.empty?

      true
    end

    def reference_edit(node, lines, revision)
      current = node.value
      path, = current.rpartition("@")
      updated = "#{path}@#{revision}"
      return if current == updated

      line = replace_scalar_line(lines.fetch(node.start_line), node, updated)
      [node.start_line, line, "#{current} -> #{updated}"]
    end

    def fallback_edit(node, lines, revision)
      current = node.value
      Validation.revision(current, "fallback-kit-ref")
      return if current == revision

      line = replace_scalar_line(lines.fetch(node.start_line), node, revision)
      [node.start_line, line, "fallback-kit-ref: #{current} -> #{revision}"]
    end

    def replace_scalar_line(line, node, value)
      raise Error, "workflow reference must be on one line" unless
        node.start_line == node.end_line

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
      line.byteslice(0, node.start_column) + scalar +
        line.byteslice(node.end_column..-1).to_s
    end

    def apply_edits(lines, edits)
      edits.sort_by!(&:first)
      line_numbers = edits.map(&:first)
      raise Error, "multiple action references on one YAML line" unless
        line_numbers.uniq.size == line_numbers.size

      updated = lines.dup
      edits.each do |number, line, _summary|
        updated[number] = line
      end
      updated.join
    end

    def file_change(source, updated, edits)
      UpgradeFileChange.new(
        relative_path: relative_path,
        path: @path,
        original: source,
        updated: updated,
        summary: edits.map(&:last).join("\n")
      )
    end

    def relative_path
      Pathname.new(@path).relative_path_from(Pathname.new(@root)).to_s
    end
  end
end
