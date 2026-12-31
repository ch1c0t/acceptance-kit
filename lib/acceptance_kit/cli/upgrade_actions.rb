# frozen_string_literal: true

require_relative "upgrade_file_writer"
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

  # Coordinates one Kit revision across the manifest and workflow files.
  class UpgradeCoordinator
    Options = Struct.new(
      :target, :manifest, :repository, :root,
      :kit_resolver, :action_resolver, keyword_init: true
    )

    def initialize(options)
      @target = options.target
      @manifest = options.manifest || ".acceptance-kit.yml"
      @repository = options.repository || "ch1c0t/acceptance-kit"
      @root = options.root || Dir.pwd
      @kit_resolver = options.kit_resolver || KitRevisionResolver
      @action_resolver = options.action_resolver || ActionRevisionResolver.new
    end

    def call
      kit = kit_upgrader
      manifest_change = kit.prepare
      workflow_changes = ActionUpgrader.new(
        root: @root, resolver: @action_resolver,
        kit_repository: @repository, kit_revision: kit.revision
      ).prepare
      UpgradeTransaction.new(@root).apply(
        [manifest_change, *workflow_changes].compact
      )
    end

    private

    def kit_upgrader
      KitUpgrader.new(
        target: @target, manifest: @manifest, repository: @repository,
        root: @root, resolver: @kit_resolver
      )
    end
  end
end
