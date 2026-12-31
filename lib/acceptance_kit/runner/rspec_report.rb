# frozen_string_literal: true

require "json"

module AcceptanceKit
  # Extracts example counts and failure messages from RSpec JSON output.
  module RSpecReport
    module_function

    def call(path, command)
      raise Error, "RSpec JSON report is missing" unless File.file?(path)

      report = JSON.parse(File.read(path))
      result(report, command)
    rescue JSON::ParserError, KeyError => e
      raise Error, "invalid RSpec JSON report: #{e.message}"
    end

    def result(report, command)
      summary = report.fetch("summary")
      { "process_exit_code" => Command.exit_code(command.status),
        "tests_total" => count(summary, "example_count"),
        "tests_failed" => count(summary, "failure_count"),
        "failure_messages" => failures(report.fetch("examples")) }
    end

    def count(summary, key)
      Validation.integer(summary.fetch(key), key)
    end

    def failures(examples)
      Validation.array(examples, "RSpec examples").filter_map do |item|
        exception = item["exception"]
        exception["message"] if exception.is_a?(Hash)
      end
    end
  end
end
