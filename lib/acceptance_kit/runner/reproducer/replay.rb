# frozen_string_literal: true

require_relative "replay/runner"

module AcceptanceKit
  # Exposes the replay protocol used by compact generated scripts.
  module Reproducer
    module_function

    def replay(descriptor, proof_id: nil)
      ReproductionRunner.new(descriptor, proof_id: proof_id).call
    end
  end
end
