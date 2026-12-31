# frozen_string_literal: true

module AcceptanceKit
  # Validates evidence describing a successful acceptance proof run.
  module GreenEvidence
    module_function

    def validate(data)
      validate_schema(data)
      EvidenceCommon.repository(data, "project")
      implementation = EvidenceCommon.pinned(data, "implementation")
      %w[suite workflow].each { |key| EvidenceCommon.pinned(data, key) }
      change = EvidenceCommon.change(data)
      validate_change(change, implementation)
      EvidenceCommon.run(data)
      result(data)
      data
    end

    def validate_schema(data)
      valid = data["schema"] == "acceptance.green.v1"
      raise Error, "wrong GREEN evidence schema" unless valid
    end

    def validate_change(change, implementation)
      same = change["repository"] == implementation["repository"]
      same &&= change["revision"] == implementation["revision"]
      raise Error, "GREEN change must pin the implementation" unless same
    end

    def result(data)
      item = Validation.object(data.fetch("result"), "result")
      code = Validation.integer(item.fetch("process_exit_code"), "exit code")
      total = Validation.integer(item.fetch("tests_total"), "tests_total")
      failed = Validation.integer(item.fetch("tests_failed"), "tests_failed")
      raise Error, "failures exceed tests" if failed > total

      messages = failure_messages(item)
      expected = passed?(code, total, failed, messages) ? "passed" : "failed"
      raise Error, "GREEN status does not match result" unless data["status"] == expected
    end

    def failure_messages(item)
      messages = Validation.array(item.fetch("failure_messages"), "messages")
      messages.each { |message| Validation.string(message, "failure message") }
      messages
    end

    def passed?(code, total, failed, messages)
      code.zero? && total.positive? && failed.zero? && messages.empty?
    end
  end
end
