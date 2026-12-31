# frozen_string_literal: true

require "fileutils"
require_relative "report/commands"
require_relative "report/formatting"
require_relative "report/proof"
require_relative "report/reproduction"
require_relative "report/selection"

module AcceptanceKit
  # Renders human-readable proof results and instructions for reproducing them.
  module MarkdownReport
    module_function

    Context = Struct.new(
      :base, :head, :changes, :selected, :missing, :results, :manifest,
      :options, keyword_init: true
    )

    def write(path, context)
      FileUtils.mkdir_p(File.dirname(path))
      File.write(path, render(context))
    end

    def render(context)
      lines = header(context)
      lines.concat(ReportSelection.lines(context.selected, context.missing))
      lines.concat(ReportProof.lines(context.results, context.manifest))
      lines.concat(ReportReproduction.lines(context))
      "#{lines.join("\n")}\n"
    end

    def header(context)
      [
        "# RED proof report", "", "Base: #{ReportFormatting.inline(context.base)}",
        "Head: #{ReportFormatting.inline(context.head)}", "",
        "Changed paths: #{context.changes.size}", ""
      ]
    end
  end
end
