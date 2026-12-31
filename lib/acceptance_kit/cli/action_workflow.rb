# frozen_string_literal: true

require "yaml"
require_relative "kit_workflow_edits"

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
      lines = source.lines
      parser = ActionWorkflowParser.new(source)
      edits = action_edits(parser, lines, resolver)
      edits.concat(kit_edits(parser, lines, kit_repository, kit_revision))
      build_change(source, lines, edits)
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

    def action_edits(parser, lines, resolver)
      parser.action_nodes.filter_map do |node|
        action_edit(node, lines, resolver)
      end
    end

    def action_edit(node, lines, resolver)
      line = lines.fetch(node.start_line)
      reference = ActionReference.parse(node.value, line, node.end_column)
      return unless reference

      release = resolver.resolve(reference.repository, reference.major)
      updated = reference.rewrite_line(line, node, release)
      return if updated == line

      summary = "#{reference.path}@#{reference.ref} -> " \
                "#{release.version} (#{release.revision})"
      [node.start_line, updated, summary]
    end

    def kit_edits(parser, lines, repository, revision)
      KitWorkflowEdits.new(
        parser.kit_workflow_jobs, lines, repository, revision
      ).call
    end

    def build_change(source, lines, edits)
      return if edits.empty?

      updated = apply_edits(lines, edits)
      Psych.parse(updated)
      file_change(source, updated, edits)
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
