# frozen_string_literal: true

require_relative "upgrade_transaction"
require_relative "action_revision_resolver"
require_relative "action_reference"
require_relative "action_workflow"
require_relative "action_upgrader"

module AcceptanceKit
  UpgradeFileChange = Struct.new(
    :relative_path, :path, :original, :updated, :summary,
    keyword_init: true
  )
end
