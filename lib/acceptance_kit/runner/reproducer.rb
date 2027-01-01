# frozen_string_literal: true

require "fileutils"
require "shellwords"
require_relative "report/formatting"
require_relative "reproducer/metadata_writer"
require_relative "reproducer/script"

module AcceptanceKit
  # Writes a standalone script that reproduces a proof with pinned inputs.
  module Reproducer
    module_function

    Inputs = Struct.new(
      :suite, :number, :base, :head, :kit, :manifest, :format,
      :change_id, :change_url, keyword_init: true
    )

    def write(root, options, manifest)
      input = inputs(root, options, manifest)
      return unless input

      path = File.expand_path("build/acceptance.red-reproduce.sh", root)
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
        change_id: options.change_id, change_url: options.change_url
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
      assignments = assignment_values(input).map do |key, value|
        "#{key}=#{Shellwords.escape(value.to_s)}"
      end.join("\n")
      ReproductionScript.render(assignments)
    end

    def assignment_values(input)
      {
        "SUITE_REPOSITORY" => input.suite,
        "SUITE_URL" => "https://github.com/#{input.suite}.git",
        "PULL_REQUEST_NUMBER" => input.number, "BASE_SHA" => input.base,
        "HEAD_SHA" => input.head, "KIT_SHA" => input.kit,
        "KIT_GIT_OBJECT_FORMAT" => ReproductionMetadataWriter.git_format(input.kit),
        "MANIFEST_PATH" => input.manifest, "GIT_OBJECT_FORMAT" => input.format,
        "CHANGE_ID" => input.change_id, "CHANGE_URL" => input.change_url,
        "EXPECTED_RUBY" => RUBY_VERSION
      }
    end
  end
end
