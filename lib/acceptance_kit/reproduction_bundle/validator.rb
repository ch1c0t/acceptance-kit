# frozen_string_literal: true

require "json"
require_relative "metadata"

module AcceptanceKit
  # Checks the files and evidence included in a downloaded proof artifact.
  class ReproductionBundleValidator
    FILES = {
      evidence: "acceptance.red-evidence.json",
      report: "acceptance.red-report.md",
      metadata: "acceptance.red-reproduction.json",
      environment: "acceptance-proof-work/environment.txt",
      diagnostics: "acceptance-proof-work/diagnostics.json"
    }.freeze
    SCRIPTS = %w[
      acceptance.red-reproduce.rb
      acceptance.red-reproduce.sh
    ].freeze
    SOURCE_ARCHIVE = "acceptance.red-source-archive.tar.gz"

    def initialize(directory, proof_id)
      @directory = directory
      @proof_id = proof_id
    end

    def call
      files = artifact_files
      evidence = Evidence.load(files.fetch(:evidence))
      validate_evidence(evidence)
      number = metadata(files, evidence)
      validate_diagnostics(files.fetch(:diagnostics))
      validate_environment(files.fetch(:environment), evidence)
      context(evidence, files, number)
    end

    private

    def artifact_files
      files = FILES.transform_values { |name| artifact_file(name) }
      files[:script] = artifact_script
      archive = File.join(@directory, SOURCE_ARCHIVE)
      files[:source_archive] = artifact_file(SOURCE_ARCHIVE) if
        File.exist?(archive) || File.symlink?(archive)
      files
    end

    def artifact_script
      paths = SCRIPTS.filter_map do |name|
        path = File.join(@directory, name)
        path if File.exist?(path) || File.symlink?(path)
      end
      raise Error, "missing reproduction script" if paths.empty?
      raise Error, "multiple reproduction scripts in artifact" if paths.size > 1

      artifact_file(File.basename(paths.first))
    end

    def artifact_file(name)
      path = File.join(@directory, name)
      valid = File.file?(path) && !File.symlink?(path)
      raise Error, "missing or unsafe artifact file: #{name}" unless valid

      path
    end

    def validate_evidence(evidence)
      raise Error, "reproduction requires RED evidence" unless
        evidence["schema"] == "acceptance.red.v1"
      raise Error, "RED evidence has no base revision" unless
        evidence.fetch("suite").key?("base_revision")
      raise Error, "RED evidence has no Kit revision" unless
        evidence.fetch("run").key?("kit_revision")
      raise Error, "RED evidence has no change URL" unless
        evidence.fetch("change").key?("url")
    end

    def metadata(files, evidence)
      ReproductionMetadata.new(
        files.fetch(:metadata), evidence, files.fetch(:script),
        files[:source_archive]
      ).call
    end

    def validate_diagnostics(path)
      Validation.object(JSON.parse(File.read(path)), "diagnostic index")
    rescue JSON::ParserError => e
      raise Error, "invalid diagnostic index: #{e.message}"
    end

    def validate_environment(path, evidence)
      ruby = evidence.fetch("run").fetch("ruby_version")
      line = File.foreach(path).find { |item| item.start_with?("Ruby: ") }
      found = line&.match?(/\b#{Regexp.escape(ruby)}\b/)
      raise Error, "environment snapshot Ruby version differs" unless found
    end

    def context(evidence, files, number)
      ReproductionBundle::Context.new(
        evidence: evidence, proofs: selected_proofs(evidence),
        script: files.fetch(:script), pull_request: number
      )
    end

    def selected_proofs(evidence)
      proofs = evidence.fetch("proofs")
      return proofs unless @proof_id

      proof = proofs.find { |item| item.fetch("id") == @proof_id }
      raise Error, "proof is not present in RED evidence: #{@proof_id}" unless
        proof

      [proof]
    end
  end
end
