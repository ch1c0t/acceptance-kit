# frozen_string_literal: true

require_relative "publisher_test"


# Tests immutable per-head reproduction records.
class PublisherArchiveTest < Minitest::Test
  include PublisherTestSupport


  def test_publishes_an_immutable_per_head_reproducer_comment
    script = "#!/usr/bin/env ruby\\nputs \"reproduce\"\\n"
    script_path = File.join(@dir, "acceptance.red-reproduce.rb")
    File.write(script_path, script)
    metadata = {
      "schema" => "acceptance.red.reproduction.v1",
      "suite_repository" => @repository,
      "pull_request" => 12,
      "base_revision" => "c" * 40,
      "head_revision" => @head,
      "kit_revision" => "b" * 40,
      "git_object_format" => "sha1",
      "kit_git_object_format" => "sha1",
      "ruby_version" => RUBY_VERSION,
      "change_id" => @data.dig("change", "id"),
      "change_url" => @data.dig("change", "url"),
      "script_sha256" => Digest::SHA256.hexdigest(script)
    }
    File.write(
      File.join(@dir, "acceptance.red-reproduction.json"),
      JSON.pretty_generate(metadata)
    )
    api = PublisherFakeAPI.new(@head)

    assert_equal "PUBLISHED", publisher(api).call
    assert_equal 2, api.created
    archive = api.items.find do |item|
      item.fetch("body").include?("Immutable RED reproduction record")
    end
    refute_nil archive
    assert_includes archive.fetch("body"), Digest::SHA256.hexdigest(script)
    assert_includes archive.fetch("body"), "puts &quot;reproduce&quot;"
    summary = api.items.find do |item|
      item.fetch("body").include?("Acceptance test RED proof")
    end
    assert_includes summary.fetch("body"), "Permanent per-head"
    assert_includes summary.fetch("body"), @head
  end
end
