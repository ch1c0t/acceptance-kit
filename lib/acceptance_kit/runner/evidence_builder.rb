# frozen_string_literal: true

require "time"

module AcceptanceKit
  # Builds versioned RED evidence from the runner inputs and proof results.
  module EvidenceBuilder
    module_function

    Request = Struct.new(:manifest, :options, :proofs, keyword_init: true)

    def call(request)
      assemble(request)
    rescue ArgumentError
      raise Error, "run attempt must be an integer"
    end

    def assemble(request)
      {
        "schema" => "acceptance.red.v1",
        "status" => status(request.proofs),
        "project" => request.manifest.fetch("project"),
        "suite" => suite_evidence(request),
        "change" => change_evidence(request),
        "run" => run_evidence(request.options),
        "proofs" => request.proofs
      }
    end

    def status(proofs)
      if proofs.all? { |proof| proof["status"] == "verified" }
        "verified"
      else
        "failed"
      end
    end

    def suite_evidence(request)
      suite = request.manifest.fetch("suite").fetch("repository")
      { "repository" => suite, "revision" => request.options.head,
        "base_revision" => request.options.base }
    end

    def change_evidence(request)
      suite = request.manifest.fetch("suite").fetch("repository")
      options = request.options
      change = { "repository" => suite, "revision" => options.head }
      change["id"] = options.change_id if options.change_id
      change["url"] = options.change_url if options.change_url
      change
    end

    def run_evidence(options)
      run = {
        "id" => options.run_id || "local-#{Process.pid}",
        "attempt" => Integer(options.attempt),
        "started_at" => Time.now.utc.iso8601,
        "ruby_version" => RUBY_VERSION
      }
      optional_run_fields(run, options)
      run
    end

    def optional_run_fields(run, options)
      run["url"] = options.run_url if options.run_url
      run["kit_revision"] = options.kit_revision if options.kit_revision
    end
  end
end
