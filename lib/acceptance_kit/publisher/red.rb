# frozen_string_literal: true

require_relative "../evidence"
require_relative "red_comment_renderer"
require_relative "red_comment_matcher"
require_relative "red_proof_record"
require_relative "red_publication_identity"

module AcceptanceKit
  # Publishes immutable proof-run records and a mutable latest-status comment.
  class RedPublisher
    MARKER = "<!-- acceptance-kit-red-proof -->"
    DEFAULT_ARTIFACT_NAME = "acceptance-kit-red-proof"
    Request = Struct.new(
      :api, :repository, :pull_request, :head, :run_id, :evidence, :report,
      :marker, :artifact_name, :reproducer, :source_archive_url,
      keyword_init: true
    )

    def initialize(request)
      @request = request
      @api = request.api
      @repository = request.repository
      @pull_request = Integer(request.pull_request)
      @head = request.head
      @run_id = request.run_id.to_s
      @evidence = request.evidence
      @marker = request.marker || MARKER
      @artifact_name = request.artifact_name || DEFAULT_ARTIFACT_NAME
      @reproducer = request.reproducer || default_reproducer
      normalize_request
      initialize_renderer(@effective_request)
    rescue ArgumentError
      raise Error, "pull request number must be positive"
    end

    def call
      return "SKIPPED: evidence missing" unless File.file?(@evidence)

      data = Evidence.load(@evidence)
      @identity.validate_evidence(data)
      return "SKIPPED: stale PR head" unless current_head == @head

      publish(data)
      "PUBLISHED"
    end

    private

    def default_reproducer
      path = File.join(File.dirname(@evidence), "acceptance.red-reproduce.rb")
      path if File.file?(path)
    end

    def normalize_request
      values = @request.to_h.merge(
        marker: @marker, artifact_name: @artifact_name,
        reproducer: @reproducer
      )
      @effective_request = Request.new(**values)
      @identity = RedPublicationIdentity.new(@effective_request)
      @identity.validate_request
    end

    def initialize_renderer(request)
      @renderer = RedCommentRenderer.new(marker: @marker, report: request.report)
      @matcher = RedCommentMatcher.new(marker: @marker)
      @record_publisher = RedProofRecordPublisher.new(request, @renderer)
    end

    def current_head
      @api.pull_request_head(@repository, @pull_request)
    end

    def publish(data)
      comments = @api.comments(@repository, @pull_request)
      archive_url = @record_publisher.call(comments, data)
      reconcile(comments, comment_body(data, archive_url))
    end

    def comment_body(data, archive_url)
      urls = artifact_urls
      options = RedCommentRenderer::Options.new(
        head: @head,
        reproducer_url: urls[RedCommentRenderer::REPRODUCER_ARTIFACT_NAME],
        bundle_url: urls[@artifact_name],
        archive_comment_url: archive_url,
        source_archive_url: @request.source_archive_url
      )
      @renderer.render(data, options)
    end

    def artifact_urls
      names = [RedCommentRenderer::REPRODUCER_ARTIFACT_NAME, @artifact_name]
      @api.artifact_download_urls(@repository, @run_id, names)
    end

    def reconcile(comments, body)
      matches = comments.select { |item| @matcher.call(item) }
      return @api.create_comment(@repository, @pull_request, body) if matches.empty?

      existing, *duplicates = matches
      @api.update_comment(@repository, existing.fetch("id"), body)
      duplicates.each do |item|
        @api.delete_comment(@repository, item.fetch("id"))
      end
    end
  end
end
