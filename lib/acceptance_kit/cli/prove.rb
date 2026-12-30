module AcceptanceKit
  module CLI
    def self.prove(args)
      options = RunnerOptions.parse(args)
      Runner.new(options).call
    rescue Error, Errno::ENOENT, KeyError => error
      warn "RED proof failed: #{error.message}"
      1
    end
  end
end
