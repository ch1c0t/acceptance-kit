# frozen_string_literal: true

require "json"

module AcceptanceKit
  # Renders a small launcher with an embedded, inspectable descriptor.
  class ReproductionScript
    TEMPLATE = <<~'RUBY'
      #!/usr/bin/env ruby
      # frozen_string_literal: true

      require "json"
      descriptor = JSON.parse(DATA.read)

      begin
        require "acceptance_kit"
      rescue LoadError
        minimum = descriptor.fetch("minimum_gem_version")
        warn "Install acceptance-kit >= #{minimum} before replaying."
        exit 2
      end

      begin
        protocol = AcceptanceKit.const_defined?(:REPRODUCTION_PROTOCOL_VERSION) &&
          AcceptanceKit::REPRODUCTION_PROTOCOL_VERSION
        unless protocol == descriptor.fetch("protocol")
          minimum = descriptor.fetch("minimum_gem_version")
          warn "Install acceptance-kit >= #{minimum} to support this protocol."
          exit 2
        end
        exit AcceptanceKit::Reproducer.replay(descriptor)
      rescue AcceptanceKit::Error, JSON::ParserError, KeyError, SystemCallError => error
        warn "RED reproduction failed: #{error.message}"
        exit 1
      end
    RUBY

    def self.render(descriptor)
      "#{TEMPLATE}__END__\n#{JSON.generate(descriptor)}\n"
    end
  end
end
