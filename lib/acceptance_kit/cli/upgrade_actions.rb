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
    Options = Struct.new(
      :target, :manifest, :repository, :root, :mode,
      :kit_resolver, :action_resolver, keyword_init: true
    )

    def initialize(options)
      @target = options.target
      @manifest = options.manifest || ".acceptance-kit.yml"
      @repository = options.repository || "ch1c0t/acceptance-kit"
      @root = options.root || Dir.pwd
      @mode = options.mode || :both
      @kit_resolver = options.kit_resolver || KitRevisionResolver
      @action_resolver = options.action_resolver || ActionRevisionResolver.new
    end

    def call
      changes = kit_changes + action_changes
      UpgradeTransaction.new(@root).apply(changes)
    end

    def kit_changes
      return [] if @mode == :actions

      change = KitUpgrader.new(
        target: @target, manifest: @manifest, repository: @repository,
        root: @root, resolver: @kit_resolver
      ).prepare
      change ? [change] : []
    end

    def action_changes
      return [] if @mode == :kit

      ActionUpgrader.new(root: @root, resolver: @action_resolver).prepare
    end
  end
end
