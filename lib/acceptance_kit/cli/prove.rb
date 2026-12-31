# frozen_string_literal: true

module AcceptanceKit
  module CLI
    def self.prove(args)
      options = RunnerOptions.parse(args)
      Runner.new(options).call
    rescue Error, Errno::ENOENT, KeyError => e
      warn "RED proof failed: #{e.message}"
      1
    end
  end
end
