# frozen_string_literal: true

require_relative "script/cache"

module AcceptanceKit
  # Renders a standalone Ruby program for replaying pinned RED proofs.
  class ReproductionScript
    def self.render(config)
      <<~RUBY
        #!/usr/bin/env ruby
        # frozen_string_literal: true

        require "fileutils"
        require "open3"
        require "rbconfig"
        require "tmpdir"

        #{ReproductionCacheSource.render}
        CONFIG = #{config.inspect}.freeze

        begin
          exit AcceptanceKit::ReproductionRunner.new(CONFIG).call
        rescue AcceptanceKit::Error, SystemCallError => error
          warn "RED reproduction failed: \#{error.message}"
          exit 1
        end
      RUBY
    end
  end
end
