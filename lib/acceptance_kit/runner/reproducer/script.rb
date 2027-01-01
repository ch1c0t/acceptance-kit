# frozen_string_literal: true

require_relative "script/cache"
require_relative "script/archive"

module AcceptanceKit
  # Renders a standalone Ruby program for replaying pinned RED proofs.
  class ReproductionScript
    def self.render(config)
      <<~RUBY
        #!/usr/bin/env ruby
        # frozen_string_literal: true

        require "digest"
        require "fileutils"
        require "json"
        require "open3"
        require "rbconfig"
        require "tmpdir"

        SOURCE_ARCHIVE_SHA256 = nil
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
