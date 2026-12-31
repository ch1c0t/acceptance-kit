# frozen_string_literal: true

require "time"

module AcceptanceKit
  # Builds versioned RED evidence from the runner inputs and proof results.
  module EvidenceBuilder
    module_function

    def call(manifest, options, proofs)
      suite = manifest.fetch("suite").fetch("repository")
      change = { "repository" => suite, "revision" => options.head }
      change["id"] = options.change_id if options.change_id
      change["url"] = options.change_url if options.change_url
      run = { "id" => options.run_id || "local-#{Process.pid}",
              "attempt" => Integer(options.attempt),
              "started_at" => Time.now.utc.iso8601, "ruby_version" => RUBY_VERSION }
      run["url"] = options.run_url if options.run_url
      run["kit_revision"] = options.kit_revision if options.kit_revision
      status = if proofs.all? { |proof| proof["status"] == "verified" }
                 "verified"
               else
                 "failed"
               end
      { "schema" => "acceptance.red.v1", "status" => status,
        "project" => manifest.fetch("project"), "suite" =>
        { "repository" => suite, "revision" => options.head,
          "base_revision" => options.base },
        "change" => change, "run" => run, "proofs" => proofs }
    rescue ArgumentError
      raise Error, "run attempt must be an integer"
    end
  end
end
