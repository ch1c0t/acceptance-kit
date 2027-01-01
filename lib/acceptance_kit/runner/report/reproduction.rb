# frozen_string_literal: true

require "shellwords"
require_relative "commands"
require_relative "formatting"

module AcceptanceKit
  # Renders local and CI-artifact instructions for reproducing a proof run.
  module ReportReproduction
    module_function

    def lines(context)
      return [] if context.results.empty?

      runner_setup(context) + diagnostics + reproduction(context)
    end

    def runner_setup(context)
      runner = context.manifest.fetch("runner")
      ReportCommands.lines("Runner setup", runner.fetch("setup", []))
    end

    def diagnostics
      [
        "", "Environment: #{ReportFormatting.inline("build/acceptance-proof-work/environment.txt")}",
        "Diagnostic index: #{ReportFormatting.inline("build/acceptance-proof-work/diagnostics.json")}",
        "Diagnostic paths below are relative to that directory.",
        "Reproduction script: #{ReportFormatting.inline("build/acceptance.red-reproduce.rb")}"
      ]
    end

    def reproduction(context)
      options = context.options
      kit = options.kit_revision
      number = ReportFormatting.pull_request_number(options.change_url)
      return [] unless kit && number

      Validation.revision(kit, "Acceptance Kit revision")
      artifact?(options) ? artifact_instructions(context) : local_instructions(context, kit, number)
    end

    def artifact?(options)
      options.respond_to?(:run_id) && options.run_id
    end

    def artifact_instructions(context)
      [
        "", "## Reproduce from the CI artifact", "",
        "Download the workflow artifact, then validate and replay it:",
        "", "~~~sh", artifact_download(context),
        "acceptance-kit reproduce --artifact-dir red-proof",
        "~~~", "",
        "To replay one proof, add --proof PROOF_ID. The command checks",
        "the bundle pins and script digest, then compares replayed evidence."
      ]
    end

    def artifact_download(context)
      options = context.options
      suite = context.manifest.fetch("suite").fetch("repository")
      artifact = artifact_name(options)
      "gh run download #{options.run_id} --repo #{Shellwords.escape(suite)} --name #{Shellwords.escape(artifact)} --dir red-proof"
    end

    def artifact_name(options)
      options.respond_to?(:artifact_name) ? options.artifact_name : "acceptance-kit-red-proof"
    end

    def local_instructions(context, kit, number)
      local_header(kit) + kit_commands(kit) +
        suite_commands(context, number) +
        ["cd acceptance-suite", reproduce_command(context, kit), "~~~", ""]
    end

    def local_header(kit)
      [
        "", "## Reproduce locally", "",
        "Requires Git and Ruby #{RUBY_VERSION}. The proof command runs",
        "the fixture prepare/build and runner setup commands above.",
        "The generated Ruby script pins Acceptance Kit to #{ReportFormatting.inline(kit)}.",
        "", "~~~sh"
      ]
    end

    def kit_commands(kit)
      format = kit.length == 64 ? "sha256" : "sha1"
      [
        "git -c init.defaultObjectFormat=#{format} clone https://github.com/ch1c0t/acceptance-kit.git acceptance-kit",
        "git -C acceptance-kit fetch origin #{kit}",
        "git -C acceptance-kit checkout --detach #{kit}"
      ]
    end

    def suite_commands(context, number)
      ReportReproductionSuite.commands(context, number)
    end

    def reproduce_command(context, kit)
      manifest = Shellwords.escape(context.options.manifest)
      [
        "ACCEPTANCE_KIT_REVISION=#{kit}",
        "ruby ../acceptance-kit/bin/acceptance-kit prove",
        "--root \"$PWD\" --manifest #{manifest}",
        "--base #{context.base} --head #{context.head}"
      ].join(" ")
    end
  end

  # Builds suite clone and revision commands for report instructions.
  module ReportReproductionSuite
    module_function

    def commands(context, number)
      clone(context) + checkout(context, number)
    end

    def clone(context)
      suite = context.manifest.fetch("suite").fetch("repository")
      command = "git clone"
      command = "git -c init.defaultObjectFormat=sha256 clone" if
        context.head.length == 64
      ["#{command} https://github.com/#{suite}.git acceptance-suite"]
    end

    def checkout(context, number)
      [
        "git -C acceptance-suite fetch origin refs/pull/#{number}/head",
        "git -C acceptance-suite fetch origin #{context.base}",
        "git -C acceptance-suite checkout --detach #{context.head}"
      ]
    end
  end
end
