# frozen_string_literal: true

require "digest"
require "json"
require "tmpdir"
require "uri"
require_relative "runner/report/formatting"

module AcceptanceKit
  # Validates a downloaded RED proof bundle and verifies an exact replay.
  class ReproductionBundle
    Context = Struct.new(
      :evidence, :proofs, :script, :pull_request, keyword_init: true
    )

    REQUIRED_FILES = [
      "acceptance.red-evidence.json",
      "acceptance.red-report.md",
      "acceptance.red-reproduce.sh",
      "acceptance.red-reproduction.json",
      "acceptance-proof-work/environment.txt",
      "acceptance-proof-work/diagnostics.json"
    ].freeze

    PIN_FIELDS = {
      "suite_repository" => ["suite", "repository"],
      "head_revision" => ["suite", "revision"],
      "base_revision" => ["suite", "base_revision"],
      "kit_revision" => ["run", "kit_revision"],
      "ruby_version" => ["run", "ruby_version"]
    }.freeze

    PROOF_FIELDS = %w[id tests status known_bad expected observed error].freeze

    def initialize(directory, proof_id = nil)
      @directory = File.expand_path(directory)
      @proof_id = proof_id
    end

    def validate
      raise Error, "artifact directory does not exist" unless
        File.directory?(@directory)

      paths = REQUIRED_FILES.to_h do |name|
        [name, artifact_file(name)]
      end
      evidence = Evidence.load(paths.fetch("acceptance.red-evidence.json"))
      validate_evidence(evidence)
      metadata = read_metadata(paths.fetch("acceptance.red-reproduction.json"))
      number = validate_metadata(metadata, evidence, paths)
      validate_diagnostics(paths.fetch("acceptance-proof-work/diagnostics.json"))
      validate_environment(paths.fetch("acceptance-proof-work/environment.txt"),
                           metadata.fetch("ruby_version"))
      Context.new(
        evidence: evidence, proofs: selected_proofs(evidence),
        script: paths.fetch("acceptance.red-reproduce.sh"),
        pull_request: number
      )
    end

    def call
      context = validate
      workspace = Dir.mktmpdir("acceptance-kit-reproduction-", @directory)
      env = { "ACCEPTANCE_REPRODUCE_DIR" => workspace }
      env["ACCEPTANCE_REPRODUCE_PROOF"] = @proof_id if @proof_id
      puts "Validated RED evidence and reproduction script."
      system(env, "bash", context.script)
      replay_path = File.join(
        workspace, "acceptance-suite", "build",
        "acceptance.red-evidence.json"
      )
      replay = Evidence.load(replay_path)
      compare_replay(context, replay)
      ids = context.proofs.map { |proof| proof.fetch("id") }
      puts "REPRODUCED: #{ids.join(", ")}"
      puts "Replay workspace: #{workspace}"
      0
    end

    private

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

    def read_metadata(path)
      data = JSON.parse(File.read(path))
      Validation.object(data, "reproduction metadata")
    rescue JSON::ParserError => e
      raise Error, "invalid reproduction metadata: #{e.message}"
    end

    def validate_metadata(metadata, evidence, paths)
      schema = metadata["schema"] == "acceptance.red.reproduction.v1"
      raise Error, "unsupported reproduction metadata schema" unless schema

      Validation.repository(metadata.fetch("suite_repository"),
                            "suite repository")
      number = Validation.integer(metadata.fetch("pull_request"),
                                  "pull request", minimum: 1)
      Validation.revision(metadata.fetch("base_revision"), "base revision")
      Validation.revision(metadata.fetch("head_revision"), "head revision")
      kit = Validation.revision(metadata.fetch("kit_revision"), "Kit revision")
      Validation.string(metadata.fetch("ruby_version"), "Ruby version")
      format = kit.length == 64 ? "sha256" : "sha1"
      validate_formats(metadata, evidence, format)
      validate_pins(metadata, evidence)
      validate_change_url(metadata, evidence, number)
      validate_script_digest(metadata, paths.fetch("acceptance.red-reproduce.sh"))
      number
    rescue KeyError => e
      raise Error, "missing reproduction metadata field: #{e.key}"
    end

    def validate_formats(metadata, evidence, kit_format)
      suite_format = evidence.fetch("suite").fetch("revision").length == 64 ?
        "sha256" : "sha1"
      raise Error, "suite Git object format differs" unless
        metadata["git_object_format"] == suite_format
      base_format = evidence.fetch("suite").fetch("base_revision").length == 64 ?
        "sha256" : "sha1"
      raise Error, "suite base revision object format differs" unless
        base_format == suite_format
      raise Error, "Kit Git object format differs" unless
        metadata["kit_git_object_format"] == kit_format
    end

    def validate_pins(metadata, evidence)
      PIN_FIELDS.each do |field, path|
        value = path.reduce(evidence) { |item, key| item.fetch(key) }
        raise Error, "reproduction #{field} differs from evidence" unless
          metadata[field] == value
      end
      change = evidence.fetch("change")
      raise Error, "reproduction change ID differs from evidence" unless
        metadata["change_id"] == change["id"]
    end

    def validate_change_url(metadata, evidence, number)
      url = evidence.fetch("change").fetch("url")
      uri = URI.parse(url)
      expected = "/#{evidence.fetch("suite").fetch("repository")}/pull/#{number}"
      valid = uri.scheme == "https" && uri.host == "github.com"
      valid &&= uri.path == expected && metadata["change_url"] == url
      raise Error, "change URL does not match reproduction pins" unless valid
    rescue URI::InvalidURIError
      raise Error, "invalid change URL in RED evidence"
    end

    def validate_script_digest(metadata, path)
      digest = metadata.fetch("script_sha256")
      valid = digest.is_a?(String) && digest.match?(/\A[0-9a-f]{64}\z/)
      raise Error, "invalid reproduction script digest" unless valid
      raise Error, "reproduction script digest differs" unless
        Digest::SHA256.file(path).hexdigest == digest
    end

    def validate_diagnostics(path)
      Validation.object(JSON.parse(File.read(path)), "diagnostic index")
    rescue JSON::ParserError => e
      raise Error, "invalid diagnostic index: #{e.message}"
    end

    def validate_environment(path, ruby_version)
      line = File.foreach(path).find { |item| item.start_with?("Ruby: ") }
      found = line && line.match?(/\b#{Regexp.escape(ruby_version)}\b/)
      raise Error, "environment snapshot Ruby version differs" unless found
    end

    def selected_proofs(evidence)
      proofs = evidence.fetch("proofs")
      return proofs unless @proof_id

      proof = proofs.find { |item| item.fetch("id") == @proof_id }
      raise Error, "proof is not present in RED evidence: #{@proof_id}" unless
        proof

      [proof]
    end

    def compare_replay(context, replay)
      compare_replay_pins(context.evidence, replay)
      compare_replay_proofs(context.proofs, replay.fetch("proofs"))
      all = context.proofs.size == context.evidence.fetch("proofs").size
      if all && context.evidence["status"] != replay["status"]
        raise Error, "replayed RED status differs from original evidence"
      end
    end

    def compare_replay_pins(original, replay)
      %w[project suite change].each do |field|
        compare_fields(original.fetch(field), replay.fetch(field), field)
      end
      %w[kit_revision ruby_version].each do |field|
        expected = original.fetch("run").fetch(field)
        actual = replay.fetch("run").fetch(field)
        raise Error, "replayed #{field} differs" unless actual == expected
      end
    end

    def compare_fields(original, replay, field)
      original.each do |key, value|
        raise Error, "replayed #{field}.#{key} differs" unless
          replay[key] == value
      end
    end

    def compare_replay_proofs(original, replay)
      expected_ids = original.map { |proof| proof.fetch("id") }
      actual_ids = replay.map { |proof| proof.fetch("id") }
      raise Error, "replayed proof selection differs" unless
        actual_ids == expected_ids

      original.zip(replay).each do |expected, actual|
        compare_proof(expected, actual)
      end
    end

    def compare_proof(expected, actual)
      PROOF_FIELDS.each do |field|
        next unless expected.key?(field) || actual.key?(field)

        raise Error, "replayed proof #{expected.fetch("id")} #{field} differs" unless
          actual[field] == expected[field]
      end
    end
  end
end
