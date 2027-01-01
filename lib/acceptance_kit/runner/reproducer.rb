# frozen_string_literal: true

require "fileutils"
require_relative "report/formatting"
require_relative "reproducer/descriptor"
require_relative "reproducer/metadata_writer"
require_relative "reproducer/script"
require_relative "reproducer/replay"

module AcceptanceKit
  # Writes compact launchers that replay proofs using the installed Kit.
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

      build_inputs(root, options, manifest, number)
    end

    def build_inputs(root, options, manifest, number)
      suite = manifest.fetch("suite").fetch("repository")
      Inputs.new(**input_values(root, options, suite, number))
    end

    def input_values(root, options, suite, number)
      suite_fields(suite, number, options)
        .merge(revision_fields(root, options))
        .merge(change_fields(options))
    end

    def suite_fields(suite, number, options)
      {
        suite: suite, number: number.to_i, base: options.base,
        head: options.head, suite_url: "https://github.com/#{suite}.git"
      }
    end

    def revision_fields(root, options)
      {
        kit: Validation.revision(options.kit_revision, "Acceptance Kit revision"),
        manifest: manifest_path(root, options.manifest),
        format: git_format(root),
        kit_url: "https://github.com/ch1c0t/acceptance-kit.git"
      }
    end

    def change_fields(options)
      { change_id: options.change_id, change_url: options.change_url }
    end
    end

    def manifest_path(root, value)
      path = File.expand_path(value, root)
      prefix = File.expand_path(root) + File::SEPARATOR
      raise Error, "manifest must be inside the suite checkout" unless
        path.start_with?(prefix)

      path.delete_prefix(prefix)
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
      ReproductionScript.render(ReproductionDescriptor.build(input))
    end
  end
end
