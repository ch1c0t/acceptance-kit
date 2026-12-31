# frozen_string_literal: true

require "fileutils"
require "json"

module AcceptanceKit
  # Builds an index of the logs and reports produced by proof execution.
  module Diagnostics
    module_function

    def write(work, proofs)
      entries = proofs.map do |proof|
        name = slug(proof.fetch("id"))
        {
          "id" => proof.fetch("id"),
          "fixture_log" => existing(work, "logs/#{name}.fixture.log"),
          "test_log" => existing(work, "logs/#{name}.test.log"),
          "rspec_report" => existing(work, "reports/#{name}.rspec.json")
        }.reject { |_, value| value.nil? }
      end
      data = {
        "environment" => existing(work, "environment.txt"),
        "setup_log" => existing(work, "logs/setup.log"),
        "proofs" => entries
      }.reject { |_, value| value.nil? }
      FileUtils.mkdir_p(work)
      path = File.join(work, "diagnostics.json")
      File.write(path, "#{JSON.pretty_generate(data)}\n")
      path
    end

    def existing(work, path)
      File.file?(File.join(work, path)) ? path : nil
    end

    def slug(value)
      value.gsub(/[^a-z0-9._-]/i, "-")
    end
  end
end
