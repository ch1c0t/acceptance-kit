# frozen_string_literal: true

require "digest"
require "json"

# Writes exact script and metadata files for publisher tests.
class PublisherReproducerFixture
  def initialize(directory, data, repository, head)
    @directory = directory
    @data = data
    @repository = repository
    @head = head
  end

  def write
    update_evidence
    script = write_script
    write_metadata(script)
    script
  end

  def add_source_archive(script)
    archive = File.join(@directory, "acceptance.red-source-archive.tar.gz")
    File.write(archive, "source bundle")
    digest = Digest::SHA256.file(archive).hexdigest
    pin_script(script, digest)
    update_metadata(script, digest)
    release_url
  end

  private

  def update_evidence
    @data["change"]["url"] =
      "https://github.com/#{@repository}/pull/12"
    @data["run"]["ruby_version"] = RUBY_VERSION
  end

  def write_script
    path = File.join(@directory, "acceptance.red-reproduce.rb")
    File.write(path, "#!/usr/bin/env ruby\nputs 'replay'\n")
    path
  end

  def pin_script(script, digest)
    content = File.read(script).sub(
      "#!/usr/bin/env ruby\n",
      "#!/usr/bin/env ruby\nSOURCE_ARCHIVE_SHA256 = \"#{digest}\"\n"
    )
    File.write(script, content)
  end

  def update_metadata(script, digest)
    data = JSON.parse(File.read(metadata_path))
    data["source_archive_sha256"] = digest
    data["script_sha256"] = Digest::SHA256.file(script).hexdigest
    File.write(metadata_path, JSON.pretty_generate(data))
  end

  def write_metadata(script)
    metadata = {
      "schema" => "acceptance.red.reproduction.v1",
      "suite_repository" => @repository, "pull_request" => 12,
      "base_revision" => @data.dig("suite", "base_revision"),
      "head_revision" => @head,
      "kit_revision" => @data.dig("run", "kit_revision"),
      "git_object_format" => "sha1", "kit_git_object_format" => "sha1",
      "ruby_version" => RUBY_VERSION,
      "change_id" => @data.dig("change", "id"),
      "change_url" => @data.dig("change", "url"),
      "script_sha256" => Digest::SHA256.file(script).hexdigest
    }
    File.write(metadata_path, JSON.pretty_generate(metadata))
  end

  def metadata_path
    File.join(@directory, "acceptance.red-reproduction.json")
  end

  def release_url
    tag = "acceptance-red-pr-12-#{@head}-123-1"
    "https://github.com/#{@repository}/releases/tag/#{tag}"
  end
end
