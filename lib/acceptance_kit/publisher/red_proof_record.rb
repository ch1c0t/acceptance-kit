# frozen_string_literal: true

require "json"
require_relative "red_archive_comment_renderer"

module AcceptanceKit
  # Creates one immutable comment for a single verified proof attempt.
  class RedProofRecordPublisher
    MARKER = "<!-- acceptance-kit-red-proof-record:"

    def initialize(request, renderer)
      @request = request
      @renderer = renderer
    end

    def call(comments, data)
      return unless reproducer_available?

      marker = marker_for(data)
      body = render(data, marker)
      existing = find_record(comments, marker)
      return existing_url(existing, body) if existing

      create_record(body)
    end

    private

    def reproducer_available?
      path = @request.reproducer
      path && File.file?(path)
    end

    def marker_for(data)
      attempt = data.fetch("run").fetch("attempt")
      "#{MARKER}#{@request.head}:#{@request.run_id}:#{attempt} -->"
    end

    def render(data, marker)
      metadata = reproduction_metadata(data)
      options = RedArchiveCommentRenderer::Options.new(
        head: @request.head, marker: marker, script: @request.reproducer,
        script_sha256: metadata.fetch("script_sha256"),
        source_archive_url: @request.source_archive_url,
        source_archive_sha256: metadata["source_archive_sha256"]
      )
      @renderer.render_archive(data, options)
    end

    def reproduction_metadata(data)
      files = reproduction_files
      ReproductionMetadata.new(
        files.fetch(:metadata), data, @request.reproducer, files[:archive]
      ).call
      JSON.parse(File.read(files.fetch(:metadata)))
    end

    def reproduction_files
      directory = File.dirname(@request.reproducer)
      metadata = File.join(directory, "acceptance.red-reproduction.json")
      archive = File.join(directory, "acceptance.red-source-archive.tar.gz")
      { metadata: metadata, archive: File.file?(archive) ? archive : nil }
    end

    def find_record(comments, marker)
      comments.find do |item|
        bot_comment?(item) && item.fetch("body", "").include?(marker)
      end
    end

    def bot_comment?(item)
      item.fetch("user", {}).fetch("login", "") == "github-actions[bot]"
    end

    def existing_url(item, body)
      raise Error, "immutable proof-run comment differs" unless
        item.fetch("body", "") == body
      comment_url(item)
    end

    def create_record(body)
      comment_url(@request.api.create_comment(
        @request.repository, @request.pull_request, body
      ))
    end

    def comment_url(item)
      return item["html_url"] if item && item["html_url"]

      id = item && item["id"]
      "https://github.com/#{@request.repository}/pull/#{@request.pull_request}#issuecomment-#{id}"
    end
  end
end
