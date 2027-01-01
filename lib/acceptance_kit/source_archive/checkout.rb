# frozen_string_literal: true

require "open3"

module AcceptanceKit
  # Verifies source evidence and checked-out repositories match the manifest.
  class SourceArchiveCheckout
    def initialize(root, kit_root)
      @root = root
      @kit_root = kit_root
    end

    def validate(suite, kit, manifest)
      validate_suite(suite, manifest)
      validate_kit(kit, manifest)
      verify_checkout(@root, suite.fetch("revision"))
      verify_checkout(@kit_root, kit)
    end

    private

    def validate_suite(suite, manifest)
      expected = manifest.fetch("suite").fetch("repository")
      raise Error, "suite repository differs from manifest" unless
        suite.fetch("repository") == expected
    end

    def validate_kit(kit, manifest)
      expected = manifest.fetch("acceptance_kit").fetch("revision")
      raise Error, "Kit revision differs from manifest" unless kit == expected
    end

    def verify_checkout(path, revision)
      actual, = Open3.capture2("git", "-C", path, "rev-parse", "HEAD")
      raise Error, "checked-out source revision differs" unless
        actual.strip == revision
    end
  end
end
