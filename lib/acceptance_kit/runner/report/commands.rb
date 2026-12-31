# frozen_string_literal: true

require "shellwords"
require_relative "formatting"

module AcceptanceKit
  # Formats configured setup and fixture commands for Markdown reports.
  module ReportCommands
    module_function

    def lines(label, list)
      return [] if list.empty?

      commands = list.map do |args|
        "- #{ReportFormatting.inline(Shellwords.join(args))}"
      end
      ["", "#{label} commands:", *commands]
    end
  end
end
