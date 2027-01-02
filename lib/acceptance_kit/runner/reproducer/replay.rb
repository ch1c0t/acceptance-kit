# frozen_string_literal: true

require_relative "replay/runner"

module AcceptanceKit
  # Exposes the replay protocol used by compact generated scripts.
  module Reproducer
    module_function

    def replay(descriptor)
      ReproductionRunner.new(descriptor).call
    end
  end
end
