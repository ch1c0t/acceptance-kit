# frozen_string_literal: true

require "json"
require "rubygems/version"

module AcceptanceKit
  # Builds and validates the portable inputs embedded in a reproducer.
  module ReproductionDescriptor
    SCHEMA = "acceptance.red.replay.v1"
    PROTOCOL = REPRODUCTION_PROTOCOL_VERSION

    module_function

    def build(input)
      validate(descriptor_fields(input))
    end

    def descriptor_fields(input)
      core_fields(input).merge(revision_fields(input)).merge(change_fields(input))
    end

    def core_fields(input)
      {
        "schema" => SCHEMA, "protocol" => PROTOCOL,
        "minimum_gem_version" => VERSION,
        "suite_repository" => input.suite,
        "suite_url" => input.suite_url ||
          "https://github.com/#{input.suite}.git",
        "pull_request_number" => input.number
      }
    end

    def revision_fields(input)
      revision_pins(input).merge(runtime_fields(input))
    end

    def revision_pins(input)
      {
        "base_sha" => input.base, "head_sha" => input.head,
        "kit_sha" => input.kit, "manifest_path" => input.manifest,
        "git_object_format" => input.format,
        "kit_git_object_format" => object_format(input.kit)
      }
    end

    def runtime_fields(input)
      {
        "kit_url" => input.kit_url ||
          "https://github.com/ch1c0t/acceptance-kit.git",
        "expected_ruby" => RUBY_VERSION
      }
    end

    def change_fields(input)
      { "change_id" => input.change_id, "change_url" => input.change_url }
    end

    def validate(data)
      Validation.object(data, "reproduction descriptor")
      validate_protocol(data)
      validate_repositories(data)
      validate_revisions(data)
      validate_runtime(data)
      validate_change(data)
      data
    rescue KeyError => e
      raise Error, "missing reproduction descriptor field: #{e.key}"
    end

    def parse_script(source)
      marker = "\n__END__\n"
      offset = source.index(marker)
      raise Error, "reproduction descriptor is missing" unless offset

      JSON.parse(source[(offset + marker.length)..])
    rescue JSON::ParserError => e
      raise Error, "invalid reproduction descriptor: #{e.message}"
    end

    def validate_protocol(data)
      raise Error, "unsupported reproduction descriptor schema" unless
        data.fetch("schema") == SCHEMA
      raise Error, "unsupported reproduction protocol" unless
        data.fetch("protocol") == PROTOCOL

      minimum = Validation.string(
        data.fetch("minimum_gem_version"), "minimum gem version"
      )
      Gem::Version.new(minimum)
    rescue ArgumentError
      raise Error, "invalid minimum gem version"
    end

    def validate_repositories(data)
      Validation.repository(data.fetch("suite_repository"), "suite repository")
      Validation.string(data.fetch("suite_url"), "suite URL")
      Validation.string(data.fetch("kit_url"), "Kit URL")
      Validation.path(data.fetch("manifest_path"), "manifest path")
      Validation.integer(data.fetch("pull_request_number"),
                         "pull request number", minimum: 1)
    end

    def validate_revisions(data)
      %w[base_sha head_sha kit_sha].each do |field|
        Validation.revision(data.fetch(field), field)
      end
      suite_format = object_format(data.fetch("head_sha"))
      kit_format = object_format(data.fetch("kit_sha"))
      valid = object_format(data.fetch("base_sha")) == suite_format
      valid &&= data.fetch("git_object_format") == suite_format
      valid &&= data.fetch("kit_git_object_format") == kit_format
      raise Error, "reproduction Git object formats differ" unless valid
    end

    def validate_runtime(data)
      Validation.string(data.fetch("expected_ruby"), "Ruby version")
    end

    def validate_change(data)
      %w[change_id change_url].each do |field|
        value = data[field]
        Validation.string(value, field) unless value.nil?
      end
    end

    def object_format(revision)
      revision.length == 64 ? "sha256" : "sha1"
    end
  end
end
