# frozen_string_literal: true

require "fileutils"
require "json"

module AcceptanceKit
  # Builds an index of the logs and reports produced by proof execution.
  module Diagnostics
    module_function

    def write(work, proofs)
      FileUtils.mkdir_p(work)
      path = File.join(work, "diagnostics.json")
      File.write(path, "#{JSON.pretty_generate(index(work, proofs))}\n")
      path
    end

    def index(work, proofs)
      {
        "environment" => existing(work, "environment.txt"),
        "setup_log" => existing(work, "logs/setup.log"),
        "proofs" => proof_entries(work, proofs)
      }.reject { |_, value| value.nil? }
    end

    def proof_entries(work, proofs)
      proofs.map { |proof| proof_entry(work, proof) }
    end

    def proof_entry(work, proof)
      name = slug(proof.fetch("id"))
      {
        "id" => proof.fetch("id"),
        "fixture_log" => existing(work, "logs/#{name}.fixture.log"),
        "test_log" => existing(work, "logs/#{name}.test.log"),
        "rspec_report" => existing(work, "reports/#{name}.rspec.json")
      }.reject { |_, value| value.nil? }
    end

    def existing(work, path)
      File.file?(File.join(work, path)) ? path : nil
    end

    def slug(value)
      value.gsub(/[^a-z0-9._-]/i, "-")
    end
  end
end
