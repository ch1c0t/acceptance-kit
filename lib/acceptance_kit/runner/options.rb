# frozen_string_literal: true

require "optparse"

module AcceptanceKit
  # Parses and stores command-line and environment options for proof execution.
  class RunnerOptions
    attr_reader :root, :manifest, :base, :head, :work_dir, :evidence, :report, :change_id, :change_url, :run_id, :run_url, :attempt,
                :kit_revision, :artifact_name, :proof

    def initialize(values)
      values.each { |key, value| instance_variable_set("@#{key}", value) }
    end

    def self.parse(args, env = ENV)
      values = defaults(env)
      parser(values).parse!(args)
      raise Error, "unexpected arguments" unless args.empty?
      raise Error, "--base and --head are required" unless
        values[:base] && values[:head]

      new(values)
    rescue OptionParser::ParseError => e
      raise Error, e.message
    end

    def self.defaults(env)
      default_paths.merge(run_options(env))
    end

    def self.default_paths
      { root: Dir.pwd, manifest: ".acceptance-kit.yml",
        work_dir: "build/acceptance-proof-work",
        evidence: "build/acceptance.red-evidence.json",
        report: "build/acceptance.red-report.md", proof: nil }
    end

    def self.run_options(env)
      { base: env["BASE_SHA"], head: env["HEAD_SHA"],
        change_id: env["ACCEPTANCE_CHANGE_ID"],
        change_url: env["ACCEPTANCE_CHANGE_URL"],
        kit_revision: env["ACCEPTANCE_KIT_REVISION"],
        run_id: env["GITHUB_RUN_ID"], run_url: env["GITHUB_RUN_URL"],
        artifact_name: env.fetch("ACCEPTANCE_ARTIFACT_NAME",
                                 "acceptance-kit-red-proof"),
        attempt: env.fetch("GITHUB_RUN_ATTEMPT", "1") }
    end

    def self.parser(values)
      OptionParser.new do |p|
        values.each_key do |key|
          p.on("--#{key.to_s.tr("_", "-")} VALUE") { |v| values[key] = v }
        end
      end
    end
  end
end
