# frozen_string_literal: true

require_relative "cli/prove"
require_relative "cli/reproduce"
require_relative "cli/publish_red"
require_relative "cli/archive_sources"
require_relative "cli/upgrade"

module AcceptanceKit
  # Command-line dispatch and shared validation for Acceptance Kit commands.
  module CLI
    module_function

    def call(args)
      command, *rest = args
      dispatch(command, rest)
    end

    def dispatch(command, args)
      case command
      when "validate-manifest" then validate(Manifest, args)
      when "validate-evidence" then validate(Evidence, args)
      when "prove" then prove(args)
      when "reproduce" then reproduce(args)
      when "publish-red" then publish_red(args)
      when "archive-sources" then archive_sources(args)
      when "upgrade" then upgrade(args)
      else
        usage
      end
    end

    def usage
      warn "usage: acceptance-kit validate-manifest|validate-evidence|prove|reproduce|publish-red|archive-sources|upgrade"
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
