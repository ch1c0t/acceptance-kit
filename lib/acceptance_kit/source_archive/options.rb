# frozen_string_literal: true

module AcceptanceKit
  # Immutable paths supplied to a source archive build.
  SourceArchiveOptions = Struct.new(
    :root, :kit_root, :manifest, :evidence, :output, keyword_init: true
  )
end
