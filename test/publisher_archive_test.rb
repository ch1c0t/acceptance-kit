# frozen_string_literal: true

require_relative "publisher_test"

# Tests immutable per-head reproduction records.
class PublisherArchiveTest < Minitest::Test
  include PublisherTestSupport

  def test_publishes_an_immutable_per_head_reproducer_comment
    prepare_reproducer
    api = PublisherFakeAPI.new(@head)
    assert_equal "PUBLISHED", publisher(api).call
    assert_archive_comments(api)
  end

  def prepare_reproducer
    script = "#!/usr/bin/env ruby\\nputs \"reproduce\"\\n"
    path = File.join(@dir, "acceptance.red-reproduce.rb")
    File.write(path, script)
    File.write(metadata_path, JSON.pretty_generate(metadata(script)))
  end

  def metadata_path
    File.join(@dir, "acceptance.red-reproduction.json")
  end

  def metadata(script)
    {
      "schema" => "acceptance.red.reproduction.v1",
      "suite_repository" => @repository, "pull_request" => 12,
      "base_revision" => "c" * 40, "head_revision" => @head,
      "kit_revision" => "b" * 40, "git_object_format" => "sha1",
      "kit_git_object_format" => "sha1", "ruby_version" => RUBY_VERSION,
      "change_id" => @data.dig("change", "id"),
      "change_url" => @data.dig("change", "url"),
      "script_sha256" => Digest::SHA256.hexdigest(script)
    }
  end

  def assert_archive_comments(api)
    assert_equal 2, api.created
    archive = find_comment(api, "Immutable RED reproduction record")
    refute_nil archive
    assert_archive_commands(archive)
    assert_summary_commands(api)
  end

  def assert_archive_commands(archive)
    assert_script_digest(archive)
    body = archive.fetch("body")
    assert_includes body, "puts &quot;reproduce&quot;"
    command = "acceptance-kit reproduce --record"
    assert_includes body, "#{command} https://github.com/#{@repository}/pull/12 --head #{@head}"
    assert_includes body, "--head #{@head} --yes"
  end

  def assert_summary_commands(api)
    summary = find_comment(api, "Acceptance test RED proof")
    body = summary.fetch("body")
    permalink = "https://github.com/#{@repository}/pull/12#issuecomment-7"
    assert_includes body, "Permanent per-head"
    assert_includes body, @head
    assert_includes body, "acceptance-kit reproduce --record #{permalink}"
    assert_includes body, "#{permalink} --yes"
    assert_includes body, "gh run download 123 --repo #{@repository}"
    assert_includes body, "--name acceptance-kit-red-proof --dir red-proof"
    assert_includes body, "acceptance-kit reproduce --artifact-dir red-proof"
  end

  def assert_script_digest(archive)
    path = File.join(@dir, "acceptance.red-reproduce.rb")
    digest = Digest::SHA256.hexdigest(File.read(path))
    assert_includes archive.fetch("body"), digest
  end

  def find_comment(api, fragment)
    api.items.find { |item| item.fetch("body").include?(fragment) }
  end
end
