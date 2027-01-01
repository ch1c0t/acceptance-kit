# frozen_string_literal: true

module AcceptanceKit
  # Compares replayed evidence with the original artifact evidence.
  class ReproductionComparison
    PROOF_FIELDS = %w[id tests status known_bad expected observed error].freeze

    def initialize(context)
      @context = context
    end

    def call(replay)
      compare_pins(replay)
      compare_proofs(replay.fetch("proofs"))
      compare_status(replay)
    end

    private

    def compare_pins(replay)
      %w[project suite change].each do |field|
        compare_fields(@context.evidence.fetch(field), replay.fetch(field), field)
      end
      %w[kit_revision ruby_version].each do |field|
        compare_run_field(field, replay)
      end
    end

    def compare_fields(original, replay, field)
      original.each do |key, value|
        raise Error, "replayed #{field}.#{key} differs" unless
          replay[key] == value
      end
    end

    def compare_run_field(field, replay)
      expected = @context.evidence.fetch("run").fetch(field)
      actual = replay.fetch("run").fetch(field)
      raise Error, "replayed #{field} differs" unless actual == expected
    end

    def compare_proofs(replay)
      expected_ids = @context.proofs.map { |proof| proof.fetch("id") }
      actual_ids = replay.map { |proof| proof.fetch("id") }
      raise Error, "replayed proof selection differs" unless
        actual_ids == expected_ids

      @context.proofs.zip(replay).each do |expected, actual|
        compare_proof(expected, actual)
      end
    end

    def compare_proof(expected, actual)
      PROOF_FIELDS.each do |field|
        next unless expected.key?(field) || actual.key?(field)

        message = "replayed proof #{expected.fetch("id")} #{field} differs"
        raise Error, message unless actual[field] == expected[field]
      end
    end

    def compare_status(replay)
      all = @context.proofs.size == @context.evidence.fetch("proofs").size
      return unless all

      original = @context.evidence.fetch("status")
      raise Error, "replayed RED status differs from original evidence" unless
        replay["status"] == original
    end
  end
end
