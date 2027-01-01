# frozen_string_literal: true

require_relative "support/publisher_test_support"

# Tests write-once RED reproduction comments and source links.
class PublisherDurableRecordTest < Minitest::Test
  include PublisherTestSupport

  def test_publishes_an_immutable_script_record_once_per_attempt
    script = prepare_reproducer
    api = PublisherFakeAPI.new(@head)
    assert_record_created(api, script)
    assert_record_reused(api, script)
    assert_record_rejects_mutation(api, script)
  end

  def test_links_the_pinned_source_release_from_both_records
    script = prepare_reproducer
    url = PublisherReproducerFixture.new(
      @dir, @data, @repository, @head
    ).add_source_archive(script)
    api = PublisherFakeAPI.new(@head)
    assert_equal "PUBLISHED",
                 publisher(api, reproducer: script,
                           source_archive_url: url).call
    digest = JSON.parse(File.read(metadata_path))
                   .fetch("source_archive_sha256")
    assert_includes api.items.first.fetch("body"), digest
    assert_includes api.items.last.fetch("body"), url
  end

  private

  def assert_record_created(api, script)
    assert_equal "PUBLISHED", publisher(api, reproducer: script).call
    assert_equal 2, api.created
    assert_embedded_script(api.items.first.fetch("body"), script)
  end

  def assert_embedded_script(record, script)
    digest = Digest::SHA256.file(script).hexdigest
    marker = "<!-- acceptance-kit-red-proof-record:#{@head}:123:1 -->"
    assert_includes record, marker
    assert_includes record, digest
    source = record.match(%r{<pre><code>(.*?)</code></pre>}m)[1]
    assert_equal File.read(script), CGI.unescapeHTML(source)
  end

  def assert_record_reused(api, script)
    record = api.items.first.fetch("body")
    assert_equal "PUBLISHED", publisher(api, reproducer: script).call
    assert_equal 2, api.created
    assert_equal 1, api.updated
    assert_equal record, api.items.first.fetch("body")
    assert_empty api.deleted
  end

  def assert_record_rejects_mutation(api, script)
    api.items.first["body"] << "changed"
    error = assert_raises(AcceptanceKit::Error) do
      publisher(api, reproducer: script).call
    end
    assert_equal "immutable proof-run comment differs", error.message
  end

  def metadata_path
    File.join(@dir, "acceptance.red-reproduction.json")
  end
end
