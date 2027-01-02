# frozen_string_literal: true

require "fileutils"
require "json"
require_relative "runner/options"
require_relative "runner/command"
require_relative "runner/command_log"
require_relative "runner/environment_snapshot"
require_relative "runner/diagnostics"
require_relative "runner/reproducer"
require_relative "runner/changes"
require_relative "runner/selection"
require_relative "runner/fixture"
require_relative "runner/test_command"
require_relative "runner/rspec_report"
require_relative "runner/verifier"
require_relative "runner/proof"
require_relative "runner/evidence_builder"
require_relative "runner/report"

module AcceptanceKit
  # Coordinates proof selection, execution, evidence, and reporting.
  class Runner
    def initialize(options, progress: ProgressReporter.from_env)
      @options = options
      @progress = progress
    end

    def call
      root = File.expand_path(@options.root)
      manifest = Manifest.load(File.expand_path(@options.manifest, root))
      verify_head(root)
      run_selection(root, manifest)
    end

    def run_selection(root, manifest)
      changes = Changes.call(root, @options.base, @options.head)
      selection = Selection.call(changes, manifest, @options.proof)
      return report_without_proofs(changes, selection, root, manifest, 1) unless
        selection.missing.empty?
      return report_without_proofs(changes, selection, root, manifest, 0) if
        selection.proofs.empty?

      run_proofs(root, manifest, changes, selection)
    end

    def run_proofs(root, manifest, changes, selection)
      work = File.expand_path(@options.work_dir, root)
      Reproducer.write(root, @options, manifest)
      prepare(root, manifest.fetch("runner").fetch("setup", []), work)
      EnvironmentSnapshot.write(root, work)
      results = execute(root, work, manifest, selection.proofs)
      evidence = save_results(root, changes, selection, manifest, results)
      evidence["status"] == "verified" ? 0 : 1
    end

    def save_results(root, changes, selection, manifest, results)
      work = File.expand_path(@options.work_dir, root)
      Diagnostics.write(work, results)
      request = EvidenceBuilder::Request.new(
        manifest: manifest, options: @options, proofs: results
      )
      evidence = EvidenceBuilder.call(request)
      Evidence.validate(evidence)
      write_evidence(evidence, root)
      write_report(changes, selection, results, root, manifest)
      evidence
    end

    def prepare(root, commands, work = File.join(root,
                                                 "build/acceptance-proof-work"))
      commands.each_with_index { |args, index| run_setup(root, work, args, index) }
    end

    def run_setup(root, work, args, index)
      label = "suite setup #{index + 1}"
      result = Command.capture(
        args, cwd: root, progress: @progress, label: label
      )
      CommandLog.append(setup_record(root, work, args, label, result),
                        progress: @progress)
      raise CommandLog.failure(args, result, progress: @progress) unless
        result.status.success?
    end

    def setup_record(root, work, args, label, result)
      CommandLog::Record.new(
        path: File.join(work, "logs", "setup.log"),
        label: label, args: args, cwd: root, result: result
      )
    end

    def verify_head(root)
      actual = Command.run(%w[git rev-parse HEAD],
                           cwd: root).stdout.strip
      raise Error, "checkout does not match --head" unless
        actual == @options.head
    end

    def execute(root, work, manifest, proofs)
      fixtures = Fixture.new(work, progress: @progress)
      proofs.map do |proof|
        ProofRun.new(
          root, work, manifest.fetch("runner"), fixtures, progress: @progress
        ).call(proof)
      end
    end

    def write_evidence(data, root)
      path = File.expand_path(@options.evidence, root)
      FileUtils.mkdir_p(File.dirname(path))
      File.write(path, "#{JSON.pretty_generate(data)}\n")
    end

    def write_report(changes, selection, results, root, manifest)
      context = MarkdownReport::Context.new(
        base: @options.base, head: @options.head, changes: changes,
        selected: selection.proofs, missing: selection.missing,
        results: results, manifest: manifest, options: @options
      )
      MarkdownReport.write(File.expand_path(@options.report, root), context)
    end

    def report_without_proofs(changes, selection, root, manifest, status)
      write_report(changes, selection, [], root, manifest)
      FileUtils.rm_f(File.expand_path(@options.evidence, root))
      status
    end
  end
end
