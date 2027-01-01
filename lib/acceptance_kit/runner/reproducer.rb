# frozen_string_literal: true

require "fileutils"
require_relative "report/formatting"
require_relative "reproducer/metadata_writer"
require_relative "reproducer/script"

module AcceptanceKit
  # Writes a standalone script that reproduces a proof with pinned inputs.
  module Reproducer
    module_function

    Inputs = Struct.new(
      :suite, :number, :base, :head, :kit, :manifest, :format,
      :change_id, :change_url, :suite_url, :kit_url, keyword_init: true
    )

    def write(root, options, manifest)
      input = inputs(root, options, manifest)
      return unless input

      path = File.expand_path("build/acceptance.red-reproduce.rb", root)
      write_script(path, render(input))
      ReproductionMetadataWriter.write(path, input)
      path
    end

    def inputs(root, options, manifest)
      number = ReportFormatting.pull_request_number(options.change_url)
      return unless number && options.kit_revision

      kit = Validation.revision(options.kit_revision, "Acceptance Kit revision")
      Inputs.new(
        suite: manifest.fetch("suite").fetch("repository"), number: number,
        base: options.base, head: options.head, kit: kit,
        manifest: options.manifest, format: git_format(root),
        change_id: options.change_id, change_url: options.change_url,
        suite_url: nil, kit_url: nil
      )
    end

    def git_format(root)
      format = EnvironmentSnapshot.git_format(root)
      raise Error, "unsupported suite Git object format" unless
        %w[sha1 sha256].include?(format)

      format
    end

    def write_script(path, source)
      FileUtils.mkdir_p(File.dirname(path))
      File.write(path, source)
      FileUtils.chmod(0o755, path)
    end

    def render(input)
      ReproductionScript.render(assignment_values(input))
    end

    def assignment_values(input)
      suite_values(input).merge(revision_values(input)).merge(change_values(input))
    end

    def suite_values(input)
      {
        "suite_repository" => input.suite,
        "suite_url" => input.suite_url ||
          "https://github.com/#{input.suite}.git",
        "pull_request_number" => input.number
      }
    end

    def revision_values(input)
      {
        "base_sha" => input.base,
        "head_sha" => input.head,
        "kit_sha" => input.kit,
        "kit_url" => input.kit_url ||
          "https://github.com/ch1c0t/acceptance-kit.git",
        "manifest_path" => input.manifest,
        "git_object_format" => input.format,
        "expected_ruby" => RUBY_VERSION
      }
    end

    def change_values(input)
      { "change_id" => input.change_id, "change_url" => input.change_url }
    end
  end
end
