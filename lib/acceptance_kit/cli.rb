# frozen_string_literal: true

require_relative "cli/prove"
require_relative "cli/reproduce"
require_relative "cli/publish_red"
require_relative "cli/upgrade"

module AcceptanceKit
  # Command-line dispatch and shared validation for Acceptance Kit commands.
  module CLI
    HELP = <<~TEXT.freeze
      Usage: acceptance-kit COMMAND [OPTIONS]

      Commands:
        validate-manifest PATH   Validate a suite proof manifest.
        validate-evidence PATH   Validate a RED evidence document.
        prove                    Run changed-test RED acceptance proofs.
        reproduce                Replay a downloaded RED proof bundle.
        publish-red              Publish a validated RED proof comment.
        upgrade                  Upgrade pinned Kit and Action revisions.

      Options:
        -h, --help                Show this help.
        -v, --version             Show the installed gem version.
    TEXT

    module_function

    def call(args)
      return help if help?(args)
      return version if version?(args)

      command, *rest = args
      dispatch(command, rest)
    end

    def help?(args)
      %w[--help -h].include?(args.first) && args.size == 1
    end

    def version?(args)
      %w[--version -v].include?(args.first) && args.size == 1
    end

    def help
      puts HELP
      0
    end

    def version
      puts "acceptance-kit #{VERSION}"
      0
    end

    def dispatch(command, args)
      case command
      when "validate-manifest" then validate(Manifest, args)
      when "validate-evidence" then validate(Evidence, args)
      when "prove" then prove(args)
      when "reproduce" then reproduce(args)
      when "publish-red" then publish_red(args)
      when "upgrade" then upgrade(args)
      else
        usage
      end
    end

    def usage
      warn "usage: acceptance-kit validate-manifest|validate-evidence|prove|reproduce|publish-red|upgrade"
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
