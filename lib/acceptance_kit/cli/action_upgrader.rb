# frozen_string_literal: true

module AcceptanceKit
  # Coordinates Kit and third-party Action upgrades across workflow files.
  class ActionUpgrader
    WORKFLOW_GLOB = ".github/workflows/**/*.{yml,yaml}"

    def initialize(kit_repository:, kit_revision:, root: Dir.pwd,
                   resolver: ActionRevisionResolver.new)
      @root = File.expand_path(root)
      @resolver = resolver
      @kit_repository = Validation.repository(
        kit_repository, "Kit repository"
      )
      @kit_revision = Validation.revision(
        kit_revision, "resolved Acceptance Kit revision"
      )
    end

    def prepare
      workflow_paths.filter_map do |path|
        ActionWorkflow.new(path, @root).prepare(
          @resolver,
          kit_repository: @kit_repository,
          kit_revision: @kit_revision
        )
      end
    end

    def call
      UpgradeTransaction.new(@root).apply(prepare)
    end

    private

    def workflow_paths
      Dir.glob(File.join(@root, WORKFLOW_GLOB)).select do |path|
        File.file?(path)
      end
    end
  end
end
