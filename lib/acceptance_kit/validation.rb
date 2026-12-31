# frozen_string_literal: true

module AcceptanceKit
  class Error < StandardError; end

  # Provides shared type, shape, and value checks for external data.
  module Validation
    REPOSITORY = %r{\A[A-Za-z0-9_.-]+/[A-Za-z0-9_.-]+\z}
    SHA = /\A(?:[a-f0-9]{40}|[a-f0-9]{64})\z/

    module_function

    def object(value, name)
      raise Error, "#{name} must be a mapping" unless value.is_a?(Hash)

      value
    end

    def string(value, name)
      valid = value.is_a?(String) && !value.empty?
      raise Error, "#{name} must be a nonempty string" unless valid

      value
    end

    def repository(value, name)
      string(value, name)
      raise Error, "invalid #{name}" unless value.match?(REPOSITORY)

      value
    end

    def revision(value, name)
      string(value, name)
      raise Error, "#{name} must be an immutable SHA" unless value.match?(SHA)

      value
    end

    def path(value, name)
      string(value, name)
      parts = value.split("/")
      valid = !value.start_with?("/") && !value.include?("\\")
      valid &&= parts.none? { |part| %w[. ..].include?(part) }
      raise Error, "invalid #{name}" unless valid

      value
    end

    def integer(value, name, minimum: 0)
      valid = value.is_a?(Integer) && value >= minimum
      raise Error, "invalid #{name}" unless valid

      value
    end

    def array(value, name, minimum: 0)
      valid = value.is_a?(Array) && value.size >= minimum
      raise Error, "#{name} must be an array" unless valid

      value
    end
  end
end
