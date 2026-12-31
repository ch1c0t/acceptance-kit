# frozen_string_literal: true

require "json"
require_relative "commands"
require_relative "formatting"

module AcceptanceKit
  # Renders proof identities, expected results, observations, and fixture details.
  module ReportProof
    module_function

    def lines(results, manifest)
      definitions = manifest.fetch("proofs").to_h do |proof|
        [proof.fetch("id"), proof]
      end
      results.flat_map do |proof|
        spec = definitions.fetch(proof.fetch("id"))
        proof_lines(proof, spec, manifest.fetch("runner"))
      end
    end

    def proof_lines(proof, spec, runner)
      target = spec.fetch("known_bad")
      name = ReportFormatting.slug(proof.fetch("id"))
      lines = introduction(proof, target)
      lines.concat(proof_details(proof, spec, runner, target, name))
    end

    def proof_details(proof, spec, runner, target, name)
      lines = test_details(proof, spec, runner)
      lines.concat(fixture(target, name))
      lines.concat(runner_details(runner, name))
      lines << "Error: #{proof["error"]}" if proof["error"]
      lines << ""
      lines
    end

    def test_details(proof, spec, runner)
      test_paths(spec) + expected(spec.fetch("expected")) +
        observed(proof["observed"])
    end

    def introduction(proof, target)
      repo = target.fetch("repository")
      revision = target.fetch("revision")
      url = "https://github.com/#{repo}/commit/#{revision}"
      ["## #{proof.fetch("id")}", "",
       "**#{proof.fetch("status").upcase}**", "",
       "Known-bad implementation: [#{repo}@#{revision}](#{url})", "",
       "Test paths:"]
    end

    def test_paths(spec)
      spec.fetch("tests").map do |path|
        "- #{ReportFormatting.inline(path)}"
      end
    end

    def expected(data)
      lines = [
        "", "Expected: exit #{ReportFormatting.inline(data.fetch("process_exit_code"))};",
        "RSpec #{data.fetch("tests_total")} examples,",
        "#{data.fetch("tests_failed")} failures.", "Required failure fragments:"
      ]
      lines.concat(data.fetch("failure_contains").map do |part|
        "- #{ReportFormatting.inline(part)}"
      end)
    end

    def observed(data)
      return [] unless data

      lines = [
        "", "Observed: exit #{ReportFormatting.inline(data.fetch("process_exit_code"))};",
        "RSpec #{data.fetch("tests_total")} examples,",
        "#{data.fetch("tests_failed")} failures.", "Observed failure messages:"
      ]
      lines.concat(data.fetch("failure_messages").map do |message|
        "- #{ReportFormatting.inline(message)}"
      end)
    end

    def fixture(target, name)
      ReportCommands.lines("Fixture prepare", target.fetch("prepare", [])) +
        ReportCommands.lines("Fixture build", target.fetch("build")) +
        ["Fixture artifact: #{ReportFormatting.inline(target.fetch("artifact"))}",
         "Fixture log: #{ReportFormatting.inline("logs/#{name}.fixture.log")}"]
    end

    def runner_details(runner, name)
      argv = ReportFormatting.inline(JSON.generate(runner.fetch("command")))
      keys = runner.fetch("environment", {}).keys
      details = ["Test argv template: #{argv}"]
      details << "Test environment keys: #{keys.map { |key| ReportFormatting.inline(key) }.join(", ")}" unless
        keys.empty?
      details << "Test log: #{ReportFormatting.inline("logs/#{name}.test.log")}"
      details << "RSpec JSON: #{ReportFormatting.inline("reports/#{name}.rspec.json")}"
      details
    end
  end
end
