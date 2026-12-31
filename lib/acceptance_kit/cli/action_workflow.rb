# frozen_string_literal: true

require "yaml"

module AcceptanceKit
  # Finds workflow step references while preserving YAML source locations.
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

  # Prepares the source-preserving edits for one workflow file.
  class ActionWorkflow
    def initialize(path, root)
      @path = path
      @root = File.expand_path(root)
    end

    def prepare(resolver)
      source = read_source
      nodes = ActionWorkflowParser.new(source).action_nodes
      return if nodes.empty?

      edits = prepare_edits(nodes, source.lines, resolver)
      return if edits.empty?

      updated = apply_edits(source.lines, edits)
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

    def prepare_edits(nodes, lines, resolver)
      nodes.filter_map do |node|
        line = lines.fetch(node.start_line)
        reference = ActionReference.parse(node.value, line, node.end_column)
        next unless reference

        release = resolver.resolve(reference.repository, reference.major)
        updated = reference.rewrite_line(line, node, release)
        [node.start_line, updated, reference, release]
      end
    end

    def apply_edits(lines, edits)
      line_numbers = edits.map(&:first)
      raise Error, "multiple action references on one YAML line" unless
        line_numbers.uniq.size == line_numbers.size

      updated = lines.dup
      edits.each do |number, line, _reference, _release|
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
        summary: change_summary(edits)
      )
    end

    def relative_path
      Pathname.new(@path).relative_path_from(Pathname.new(@root)).to_s
    end

    def change_summary(edits)
      edits.map do |_number, _line, reference, release|
        "#{reference.path}@#{reference.ref} -> #{release.version} (#{release.revision})"
      end.join("\n")
    end
  end
end
