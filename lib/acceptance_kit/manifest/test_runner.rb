module AcceptanceKit
  module TestRunnerManifest
    module_function

    TOKENS = %w[artifact report tests].freeze

    def validate(value)
      item = Validation.object(value, "runner")
      keys = %w[adapter command environment]
      raise Error, "unknown runner option" unless (item.keys - keys).empty?
      raise Error, "unsupported report adapter" unless
        item.fetch("adapter") == "rspec-json-v1"
      command(item.fetch("command"))
      environment(item.fetch("environment", {}))
      item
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
