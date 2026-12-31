# frozen_string_literal: true

require "time"

module AcceptanceKit
  # Builds versioned RED evidence from the runner inputs and proof results.
  module EvidenceBuilder
    module_function

    Request = Struct.new(:manifest, :options, :proofs, keyword_init: true)

    def call(request)
      options = request.options
      manifest = request.manifest
      suite = manifest.fetch("suite").fetch("repository")
      {
        "schema" => "acceptance.red.v1",
        "status" => status(request.proofs),
        "project" => manifest.fetch("project"),
        "suite" => suite_evidence(suite, options),
        "change" => change_evidence(suite, options),
        "run" => run_evidence(options),
        "proofs" => request.proofs
      }
    rescue ArgumentError
      raise Error, "run attempt must be an integer"
    end

    def status(proofs)
      if proofs.all? { |proof| proof["status"] == "verified" }
        "verified"
      else
        "failed"
      end
    end

    def suite_evidence(suite, options)
      { "repository" => suite, "revision" => options.head,
        "base_revision" => options.base }
    end

    def change_evidence(suite, options)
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
