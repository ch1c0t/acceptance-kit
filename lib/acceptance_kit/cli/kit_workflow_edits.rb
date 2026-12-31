# frozen_string_literal: true

module AcceptanceKit
  # Rewrites one YAML scalar while retaining its quoting and line suffix.
  class WorkflowScalar
    def self.replace(lines, node, value)
      raise Error, "workflow reference must be on one line" unless
        node.start_line == node.end_line

      line = lines.fetch(node.start_line)
      raw = line.byteslice(
        node.start_column, node.end_column - node.start_column
      )
      scalar = quote(raw, value)
      line.byteslice(0, node.start_column) + scalar +
        line.byteslice(node.end_column..-1).to_s
    end

    def self.quote(raw, value)
      return %("#{value}") if raw.start_with?('"')
      return "'#{value}'" if raw.start_with?("'")

      value
    end

    private_class_method :quote
  end

  # Plans updates to Kit reusable workflows and publisher fallback inputs.
  class KitWorkflowEdits
    def initialize(jobs, lines, repository, revision)
      @jobs = jobs
      @lines = lines
      @repository = repository
      @revision = revision
    end

    def call
      @jobs.flat_map do |uses, fallback|
        next [] unless kit_reference?(uses.value)

        [reference_edit(uses), fallback_edit(fallback)].compact
      end
    end

    private

    def kit_reference?(value)
      prefix = "#{@repository}/.github/workflows/"
      return false unless value.start_with?(prefix)

      _path, separator, ref = value.rpartition("@")
      raise Error, "invalid Kit reusable workflow reference: #{value}" if
        separator.empty? || ref.empty?

      true
    end

    def reference_edit(node)
      current = node.value
      path, = current.rpartition("@")
      updated = "#{path}@#{@revision}"
      return if current == updated

      line_edit(node, updated, "#{current} -> #{updated}")
    end

    def fallback_edit(node)
      return unless node

      current = node.value
      Validation.revision(current, "fallback-kit-ref")
      return if current == @revision

      line_edit(
        node, @revision, "fallback-kit-ref: #{current} -> #{@revision}"
      )
    end

    def line_edit(node, value, summary)
      line = WorkflowScalar.replace(@lines, node, value)
      [node.start_line, line, summary]
    end
  end
end
