# frozen_string_literal: true

module AcceptanceKit
  # Compares observed test results with the expected known-bad outcome.
  module ProofVerifier
    module_function

    def call(observed, expected)
      expected = ProofManifest.expected(expected)
      validate_counts(observed, expected)
      validate_failure_details(observed, expected)
    end

    def validate_counts(observed, expected)
      %w[process_exit_code tests_total tests_failed].each do |key|
        actual = observed.fetch(key)
        wanted = expected.fetch(key)
        raise Error, "expected #{key}=#{wanted}, got #{actual}" unless
          actual == wanted
      end
    end

    def validate_failure_details(observed, expected)
      expected.fetch("failure_contains").each do |fragment|
        found = observed.fetch("failure_messages").any? do |message|
          message.include?(fragment)
        end
        raise Error, "expected failure detail absent: #{fragment}" unless found
      end
    end
  end
end
