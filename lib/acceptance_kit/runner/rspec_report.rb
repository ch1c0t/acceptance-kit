# frozen_string_literal: true

require "json"

module AcceptanceKit
  # Extracts example counts and failure messages from RSpec JSON output.
  module RSpecReport
    module_function

    def call(path, command)
      raise Error, "RSpec JSON report is missing" unless File.file?(path)

      data = JSON.parse(File.read(path))
      summary = data.fetch("summary")
      total = count(summary, "example_count")
      failed = count(summary, "failure_count")
      messages = failures(data.fetch("examples"))
      { "process_exit_code" => Command.exit_code(command.status),
        "tests_total" => total, "tests_failed" => failed,
        "failure_messages" => messages }
    rescue JSON::ParserError, KeyError => e
      raise Error, "invalid RSpec JSON report: #{e.message}"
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
