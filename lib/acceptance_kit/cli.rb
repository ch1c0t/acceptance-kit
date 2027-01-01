# frozen_string_literal: true

require_relative "cli/prove"
require_relative "cli/reproduce"
require_relative "cli/publish_red"
require_relative "cli/archive_sources"
require_relative "cli/archive_sources_options"
require_relative "cli/upgrade"

module AcceptanceKit
  # Command-line dispatch and shared validation for Acceptance Kit commands.
  module CLI
    COMMANDS = {
      "validate-manifest" => :validate_manifest,
      "validate-evidence" => :validate_evidence,
      "prove" => :prove,
      "reproduce" => :reproduce,
      "publish-red" => :publish_red,
      "archive-sources" => :archive_sources,
      "upgrade" => :upgrade
    }.freeze

    module_function

    def call(args)
      command, *rest = args
      method = COMMANDS[command]
      return public_send(method, rest) if method

      usage
    end

    def validate_manifest(args)
      validate(Manifest, args)
    end

    def validate_evidence(args)
      validate(Evidence, args)
    end

    def usage
      warn "usage: acceptance-kit #{COMMANDS.keys.join("|")}"
      2
    end

    def validate(validator, args)
      raise Error, "expected one path" unless args.size == 1

      validator.load(args.first)
      puts "VALID: #{args.first}"
      0
    rescue Error, Errno::ENOENT, KeyError => e
      warn "INVALID: #{e.message}"
      1
    end
  end
end
