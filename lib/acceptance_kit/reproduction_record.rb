# frozen_string_literal: true

require_relative "reproduction_record/locator"
require_relative "reproduction_record/fetcher"
require_relative "reproduction_record/validator"

module AcceptanceKit
  # Validates and optionally replays an immutable GitHub RED record.
  class ReproductionRecord
    def initialize(url, head: nil, fetcher: GitHubCommentFetcher.new,
                   replay: Reproducer.method(:replay))
      @locator = ReproductionRecordLocator.new(url, head: head).call
      @fetcher = fetcher
      @replay = replay
    end

    def validate
      comment = @fetcher.call(@locator)
      ReproductionRecordValidator.new(@locator, comment).call
    end

    def call(execute: false, proof_id: nil)
      descriptor = validate
      announce(descriptor, execute)
      return 0 unless execute

      puts "Executing the validated, pinned RED proof."
      @replay.call(descriptor, proof_id: proof_id)
    end

    private

    def announce(descriptor, execute)
      puts "VALID RECORD: #{@locator.repository} PR ##{@locator.pull_request}"
      puts "Suite source: #{descriptor.fetch("suite_url")}"
      puts "Suite base: #{descriptor.fetch("base_sha")}"
      puts "Suite head: #{descriptor.fetch("head_sha")}"
      puts "Kit source: #{descriptor.fetch("kit_url")}"
      puts "Kit revision: #{descriptor.fetch("kit_sha")}"
      puts "Not executed. Pass --yes to run the pinned proof." unless execute
    end
  end
end
