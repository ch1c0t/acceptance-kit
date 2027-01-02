# frozen_string_literal: true

require "digest"
require "json"

module AcceptanceKit
  # Persists the fixed inputs and digest for a reproduction Ruby script.
  class ReproductionMetadataWriter
    def self.write(path, input)
      data = attributes(input).merge(
        "script_sha256" => Digest::SHA256.file(path).hexdigest
      )
      target = path.sub(
        /acceptance\.red-reproduce\.(?:rb|sh)\z/,
        "acceptance.red-reproduction.json"
      )
      File.write(target, "#{JSON.pretty_generate(data)}\n")
    end

    def self.attributes(input)
      identity(input).merge(change_fields(input)).merge(replay_fields(input))
    end

    def self.identity(input)
      suite_fields(input).merge(revision_fields(input))
    end

    def self.suite_fields(input)
      {
        "schema" => "acceptance.red.reproduction.v1",
        "suite_repository" => input.suite,
        "pull_request" => input.number.to_i
      }
    end

    def self.revision_fields(input)
      {
        "base_revision" => input.base,
        "head_revision" => input.head,
        "kit_revision" => input.kit,
        "git_object_format" => input.format,
        "kit_git_object_format" => git_format(input.kit),
        "ruby_version" => RUBY_VERSION
      }
    end

    def self.change_fields(input)
      { "change_id" => input.change_id, "change_url" => input.change_url }
    end

    def self.replay_fields(input)
      descriptor = ReproductionDescriptor.build(input)
      {
        "replay_protocol" => descriptor.fetch("protocol"),
        "minimum_gem_version" => descriptor.fetch("minimum_gem_version"),
        "manifest_path" => descriptor.fetch("manifest_path"),
        "suite_url" => descriptor.fetch("suite_url"),
        "kit_url" => descriptor.fetch("kit_url")
      }
    end

    def self.git_format(revision)
      revision.length == 64 ? "sha256" : "sha1"
    end
  end
end
