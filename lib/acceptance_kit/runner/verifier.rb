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
        validate_count(observed, expected, key)
      end
    end

    def validate_count(observed, expected, key)
      actual = observed.fetch(key)
      wanted = expected.fetch(key)
      return if actual == wanted

      raise Error, "expected #{key}=#{wanted}, got #{actual}"
    end

    def validate_failure_details(observed, expected)
      messages = observed.fetch("failure_messages")
      expected.fetch("failure_contains").each do |fragment|
        validate_fragment(messages, fragment)
      end
    end

    def validate_fragment(messages, fragment)
      found = messages.any? { |message| message.include?(fragment) }
      raise Error, "expected failure detail absent: #{fragment}" unless found
    end
  end
end
