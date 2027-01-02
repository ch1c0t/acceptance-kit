# frozen_string_literal: true

module AcceptanceKit
  # Binds RED evidence to its repository, PR head, and workflow run.
  class RedPublisherIdentity
    def initialize(repository:, head:, run_id:)
      @repository = repository
      @head = head
      @run_id = run_id.to_s
    end

    def call(data)
      validate_revisions(data)
      validate_run(data.fetch("run"))
    end

    private

    def validate_revisions(data)
      [data.fetch("suite"), data.fetch("change")].each do |item|
        valid = item.fetch("repository") == @repository &&
                item.fetch("revision") == @head
        raise Error, "evidence does not match the requested PR head" unless
          valid
      end
    end

    def validate_run(run)
      raise Error, "evidence run ID does not match" unless
        run.fetch("id").to_s == @run_id
    end
  end
end
