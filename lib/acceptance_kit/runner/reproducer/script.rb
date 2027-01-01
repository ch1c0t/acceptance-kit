# frozen_string_literal: true

require "json"

module AcceptanceKit
  # Renders a small launcher with an embedded, inspectable descriptor.
  class ReproductionScript
    def self.render(descriptor)
      <<~RUBY + "__END__\n#{JSON.generate(descriptor)}\n"
        #!/usr/bin/env ruby
        # frozen_string_literal: true

        require "json"

        begin
          require "acceptance_kit"
        rescue LoadError
          warn "Install acceptance-kit before replaying: gem install acceptance-kit"
          exit 2
        end

        begin
          descriptor = JSON.parse(DATA.read)
          protocol = AcceptanceKit.const_defined?(:REPRODUCTION_PROTOCOL_VERSION) &&
            AcceptanceKit::REPRODUCTION_PROTOCOL_VERSION
          unless protocol == descriptor.fetch("protocol")
            warn "Installed acceptance-kit does not support this replay protocol."
            exit 2
          end
          exit AcceptanceKit::Reproducer.replay(descriptor)
        rescue AcceptanceKit::Error, JSON::ParserError, KeyError, SystemCallError => error
          warn "RED reproduction failed: \#{error.message}"
          exit 1
        end
      RUBY
    end
  end
end
