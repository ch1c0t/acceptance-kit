# frozen_string_literal: true

require "yaml"
require_relative "manifest/proof"
require_relative "manifest/test_runner"

module AcceptanceKit
  # Loads and validates the Acceptance Kit project manifest.
  class Manifest
    KEYS = %w[version project suite acceptance_kit selection runner proofs].freeze

    def self.load(path)
      validate(YAML.safe_load_file(path, aliases: false))
    rescue Psych::Exception => e
      raise Error, "invalid YAML: #{e.message}"
    rescue KeyError => e
      raise Error, "missing manifest field: #{e.key}"
    end

    def self.validate(data)
      data = Validation.object(data, "manifest")
      validate_fields(data)
      validate_version(data)
      validate_repositories(data)
      validate_components(data)
      data
    end

    def self.validate_fields(data)
      unknown = data.keys - KEYS
      raise Error, "unknown manifest fields: #{unknown.join(", ")}" unless
        unknown.empty?
    end

    def self.validate_version(data)
      raise Error, "unsupported manifest version" unless data["version"] == 1
    end

    def self.validate_repositories(data)
      %w[project suite].each do |key|
        item = Validation.object(data.fetch(key), key)
        Validation.repository(item.fetch("repository"), "#{key} repository")
      end
    end

    def self.validate_components(data)
      validate_kit(data.fetch("acceptance_kit"))
      validate_selection(data.fetch("selection"))
      TestRunnerManifest.validate(data.fetch("runner"))
      ProofManifest.validate_all(data.fetch("proofs"),
                                 data["selection"].fetch("test_roots"))
    end
    private_class_method :validate_fields, :validate_version,
                         :validate_repositories, :validate_components

    def self.validate_kit(value)
      item = Validation.object(value, "acceptance_kit")
      unknown = item.keys - ["revision"]
      raise Error, "unknown acceptance_kit fields" unless unknown.empty?

      Validation.revision(item.fetch("revision"), "Acceptance Kit revision")
    end

    def self.validate_selection(value)
      item = Validation.object(value, "selection")
      roots = Validation.array(item.fetch("test_roots"), "test roots",
                               minimum: 1)
      roots.each { |root| Validation.path(root, "test root") }
      raise Error, "test roots must end with /" unless roots.all? { |root| root.end_with?("/") }

      %w[shared_paths manifest_paths].each do |key|
        Validation.array(item.fetch(key), key).each do |path|
          Validation.path(path, key)
        end
      end
    end
  end
end
