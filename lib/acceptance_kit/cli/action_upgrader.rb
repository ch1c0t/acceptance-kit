# frozen_string_literal: true

module AcceptanceKit
  # Coordinates upgrades across the repository's GitHub workflow files.
  class ActionUpgrader
    WORKFLOW_GLOB = ".github/workflows/**/*.{yml,yaml}"

    def initialize(root: Dir.pwd, resolver: ActionRevisionResolver.new)
      @root = File.expand_path(root)
      @resolver = resolver
    end

    def prepare
      workflow_paths.filter_map do |path|
        ActionWorkflow.new(path, @root).prepare(@resolver)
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
