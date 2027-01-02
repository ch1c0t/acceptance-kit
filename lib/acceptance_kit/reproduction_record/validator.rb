# frozen_string_literal: true

require_relative "comment"
require_relative "script"
require_relative "identity"

module AcceptanceKit
  # Validates the complete permanent-record envelope before replay.
  class ReproductionRecordValidator
    def initialize(locator, comment)
      @locator = locator
      @comment = comment
    end

    def call
      record = ReproductionRecordComment.new(@locator, @comment).call
      descriptor = ReproductionRecordScript.new(record).call
      ReproductionRecordIdentity.new(@locator, record).call(descriptor)
      descriptor
    end
  end
end
