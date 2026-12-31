# frozen_string_literal: true

module AcceptanceKit
  # Validates runner commands, environment settings, and setup steps from a manifest.
  module TestRunnerManifest
    module_function

    TOKENS = %w[artifact report tests].freeze

    def validate(value)
      item = Validation.object(value, "runner")
      validate_keys(item)
      validate_adapter(item)
      args = item.fetch("command")
      command(args)
      env = environment(item.fetch("environment", {}))
      setup(item.fetch("setup", []))
      validate_artifact_binding(args, env)
      item
    end

    def validate_keys(item)
      keys = %w[adapter command environment setup]
      raise Error, "unknown runner option" unless (item.keys - keys).empty?
    end

    def validate_adapter(item)
      valid = item.fetch("adapter") == "rspec-json-v1"
      raise Error, "unsupported report adapter" unless valid
    end

    def validate_artifact_binding(args, env)
      used = args.any? { |arg| arg.include?("{artifact}") }
      used ||= env.values.any? { |value| value.include?("{artifact}") }
      raise Error, "runner must receive {artifact}" unless used
    end

    def setup(value)
      Validation.array(value, "runner setup").each do |command|
        args = Validation.array(command, "setup command", minimum: 1)
        args.each { |arg| Validation.string(arg, "setup argument") }
      end
    end

    def command(value)
      args = Validation.array(value, "runner command", minimum: 1)
      args.each { |arg| token_string(arg, TOKENS, "command argument") }
      raise Error, "command needs {report} once" unless
        args.count("{report}") == 1
      raise Error, "command needs {tests} once" unless
        args.count("{tests}") == 1
    end

    def environment(value)
      vars = Validation.object(value, "runner environment")
      vars.each do |key, val|
        valid = key.match?(/\A[A-Z_][A-Z0-9_]*\z/)
        raise Error, "invalid environment key" unless valid

        token_string(val, %w[artifact report], "environment value")
      end
    end

    def token_string(value, allowed, name)
      Validation.string(value, name)
      tokens = value.scan(/\{([^}]+)\}/).flatten
      raise Error, "unsupported placeholder in #{name}" unless
        (tokens - allowed).empty?

      value
    end
  end
end
