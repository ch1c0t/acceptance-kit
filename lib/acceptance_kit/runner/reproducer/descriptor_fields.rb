# frozen_string_literal: true

module AcceptanceKit
  # Builds the immutable inputs embedded in compact reproduction launchers.
  module ReproductionDescriptorFields
    module_function

    def build(input)
      core_fields(input).merge(revision_fields(input)).merge(change_fields(input))
    end

    def core_fields(input)
      {
        "schema" => ReproductionDescriptor::SCHEMA,
        "protocol" => ReproductionDescriptor::PROTOCOL,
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
        "kit_git_object_format" => git_format(input.kit)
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

    def git_format(revision)
      revision.length == 64 ? "sha256" : "sha1"
    end
  end
end
