require "fileutils"
require "json"
require_relative "runner/options"
require_relative "runner/command"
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
  class Runner
    def initialize(options)
      @options = options
    end

    def call
      root = File.expand_path(@options.root)
      manifest = Manifest.load(File.expand_path(@options.manifest, root))
      verify_head(root)
      changes = Changes.call(root, @options.base, @options.head)
      selected = Selection.call(changes, manifest)
      return report_only(changes, selected, root, manifest) unless
        selected.missing.empty?
      return no_tests(changes, selected, root, manifest) if
        selected.proofs.empty?
      prepare(root, manifest.fetch("runner").fetch("setup", []))
      results = execute(root, manifest, selected.proofs)
      evidence = EvidenceBuilder.call(manifest, @options, results)
      Evidence.validate(evidence)
      write_evidence(evidence, root)
      write_report(changes, selected, results, root, manifest)
      evidence["status"] == "verified" ? 0 : 1
    end

    def prepare(root, commands)
      commands.each do |args|
        result = Command.run(args, cwd: root)
        $stdout.write(result.stdout)
        $stderr.write(result.stderr)
      end
    end

    def verify_head(root)
      actual = Command.run(["git", "rev-parse", "HEAD"],
        cwd: root).stdout.strip
      raise Error, "checkout does not match --head" unless
        actual == @options.head
    end

    def execute(root, manifest, proofs)
      work = File.expand_path(@options.work_dir, root)
      fixtures = Fixture.new(work)
      proofs.map do |proof|
        ProofRun.new(root, work, manifest.fetch("runner"), fixtures).call(proof)
      end
    end

    def write_evidence(data, root)
      path = File.expand_path(@options.evidence, root)
      FileUtils.mkdir_p(File.dirname(path))
      File.write(path, JSON.pretty_generate(data) + "\n")
    end

    def write_report(changes, selection, results, root, manifest)
      MarkdownReport.write(File.expand_path(@options.report, root),
        @options.base, @options.head, changes, selection.proofs,
        selection.missing, results, manifest: manifest, options: @options)
    end

    def report_only(changes, selection, root, manifest)
      write_report(changes, selection, [], root, manifest)
      FileUtils.rm_f(File.expand_path(@options.evidence, root))
      1
    end

    def no_tests(changes, selection, root, manifest)
      write_report(changes, selection, [], root, manifest)
      FileUtils.rm_f(File.expand_path(@options.evidence, root))
      0
    end
  end
end
