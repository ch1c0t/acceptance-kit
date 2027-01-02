# frozen_string_literal: true

require_relative "../reproduction_bundle/metadata"

module AcceptanceKit
  # Publishes an append-only record for one immutable suite revision.
  class RedArchivePublisher
    MARKER_PREFIX = "<!-- acceptance-kit-red-proof-head:"
    Request = Struct.new(
      :api, :repository, :pull_request, :head, :evidence, :renderer,
      keyword_init: true
    )

    def initialize(request)
      @api = request.api
      @repository = request.repository
      @pull_request = request.pull_request
      @head = request.head
      @evidence = request.evidence
      @renderer = request.renderer
    end

    def call(comments, data)
      path = reproducer_path
      return unless File.file?(path) || File.symlink?(path)

      digest = validate_reproducer(path, data)
      existing = find_record(comments)
      return comment_url(existing) if existing

      publish_record(path, digest)
    end

    private

    def reproducer_path
      File.join(File.dirname(@evidence), RedCommentRenderer::REPRODUCER_ARTIFACT_NAME)
    end

    def validate_reproducer(path, data)
      valid = File.file?(path) && !File.symlink?(path)
      raise Error, "unsafe reproduction script file" unless valid

      metadata = File.join(File.dirname(path), RedCommentRenderer::METADATA_FILE_NAME)
      valid = File.file?(metadata) && !File.symlink?(metadata)
      raise Error, "missing reproduction metadata" unless valid

      number = ReproductionMetadata.new(metadata, data, path).call
      raise Error, "reproduction pull request differs" unless number == @pull_request

      Digest::SHA256.file(path).hexdigest
    end

    def find_record(comments)
      matcher = RedCommentMatcher.new(marker: marker, legacy: false)
      comments.find { |item| matcher.call(item) }
    end

    def marker
      "#{MARKER_PREFIX}#{@head} -->"
    end

    def publish_record(path, digest)
      record = RedCommentRenderer::Archive.new(
        head: @head, marker: marker, digest: digest,
        repository: @repository, pull_request: @pull_request
      )
      body = @renderer.render_archive(record: record, reproducer: File.read(path))
      return unless body

      comment_url(@api.create_comment(@repository, @pull_request, body))
    end

    def comment_url(item)
      return item.fetch("html_url") if item["html_url"]

      "https://github.com/#{@repository}/pull/#{@pull_request}#issuecomment-#{item.fetch("id")}"
    end
  end
end
