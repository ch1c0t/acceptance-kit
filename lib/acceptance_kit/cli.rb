# frozen_string_literal: true

require_relative "cli/prove"
require_relative "cli/publish_red"
require_relative "cli/upgrade"

module AcceptanceKit
  # Command-line dispatch and shared validation for Acceptance Kit commands.
  module CLI
    module_function

    def call(args)
      command, *rest = args
      case command
      when "validate-manifest" then validate(Manifest, rest)
      when "validate-evidence" then validate(Evidence, rest)
      when "prove" then prove(rest)
      when "publish-red" then publish_red(rest)
      when "upgrade" then upgrade(rest)
      else
        warn "usage: acceptance-kit validate-manifest|validate-evidence|prove|publish-red|upgrade"
        2
      end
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
