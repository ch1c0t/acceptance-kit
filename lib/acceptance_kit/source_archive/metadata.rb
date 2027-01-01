# frozen_string_literal: true

require "digest"
require "json"

module AcceptanceKit
  # Pins the source archive into the script and reproduction metadata.
  class SourceArchiveMetadata
    def initialize(evidence, output)
      @directory = File.dirname(evidence)
      @output = output
    end

    def call
      script = path("acceptance.red-reproduce.rb")
      metadata = path("acceptance.red-reproduction.json")
      regular_file!(script, "reproduction script")
      regular_file!(metadata, "reproduction metadata")
      regular_file!(@output, "source archive")
      write_metadata(script, metadata)
    rescue JSON::ParserError => e
      raise Error, "invalid reproduction metadata: #{e.message}"
    end

    private

    def path(name)
      File.join(@directory, name)
    end

    def regular_file!(file, name)
      valid = File.file?(file) && !File.symlink?(file)
      raise Error, "missing or unsafe #{name}" unless valid
    end

    def write_metadata(script, metadata)
      digest = Digest::SHA256.file(@output).hexdigest
      File.write(script, pin_script(File.read(script), digest))
      data = JSON.parse(File.read(metadata))
      data["source_archive_sha256"] = digest
      data["script_sha256"] = Digest::SHA256.file(script).hexdigest
      File.write(metadata, "#{JSON.pretty_generate(data)}
")
    end

    def pin_script(source, digest)
      match = source.match(/^SOURCE_ARCHIVE_SHA256 = (nil|"([0-9a-f]{64})")$/)
      raise Error, "reproduction script archive pin is missing" unless match
      raise Error, "reproduction script source archive pin differs" if
        match[2] && match[2] != digest
      return source if match[2] == digest

      source.sub(match[0], "SOURCE_ARCHIVE_SHA256 = "#{digest}"")
    end
  end
end
