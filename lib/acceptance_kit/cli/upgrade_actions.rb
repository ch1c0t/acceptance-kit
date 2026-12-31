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

  # Coordinates Kit and Action revisions before one transactional apply.
  class UpgradeCoordinator
    def initialize(target:, manifest: ".acceptance-kit.yml",
                   repository: "ch1c0t/acceptance-kit", root: Dir.pwd,
                   mode: :both, kit_resolver: KitRevisionResolver,
                   action_resolver: ActionRevisionResolver.new)
      @target = target
      @manifest = manifest
      @repository = repository
      @root = root
      @mode = mode
      @kit_resolver = kit_resolver
      @action_resolver = action_resolver
    end

    def call
      changes = []
      if @mode != :actions
        change = KitUpgrader.new(
          target: @target, manifest: @manifest, repository: @repository,
          root: @root, resolver: @kit_resolver
        ).prepare
        changes << change if change
      end
      if @mode != :kit
        changes.concat ActionUpgrader.new(
          root: @root, resolver: @action_resolver
        ).prepare
      end
      UpgradeTransaction.new(@root).apply(changes)
    end
  end
end
