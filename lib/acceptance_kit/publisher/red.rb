# frozen_string_literal: true

require_relative "../evidence"
require_relative "red_archive_publisher"
require_relative "red_comment_renderer"
require_relative "red_comment_matcher"

module AcceptanceKit
  # Publishes validated RED evidence and append-only per-head records.
  class RedPublisher
    MARKER = "<!-- acceptance-kit-red-proof -->"
    DEFAULT_ARTIFACT_NAME = "acceptance-kit-red-proof"
    Request = Struct.new(
      :api, :repository, :pull_request, :head, :run_id, :evidence, :report,
      :marker, :artifact_name, keyword_init: true
    )

    def initialize(request)
      assign_request(request)
      validate_request
      initialize_helpers(request)
    rescue ArgumentError
      raise Error, "pull request number must be positive"
    end

    def assign_request(request)
      @api = request.api
      @repository = request.repository
      @pull_request = Integer(request.pull_request)
      @head = request.head
      @run_id = request.run_id.to_s
      @evidence = request.evidence
      @marker = request.marker || MARKER
      @artifact_name = request.artifact_name || DEFAULT_ARTIFACT_NAME
    end

    def initialize_helpers(request)
      @renderer = RedCommentRenderer.new(
        marker: @marker, report: request.report,
        artifact_name: @artifact_name
      )
      @matcher = RedCommentMatcher.new(marker: @marker)
      @archive = RedArchivePublisher.new(
        RedArchivePublisher::Request.new(
          api: @api, repository: @repository, pull_request: @pull_request,
          head: @head, evidence: @evidence, renderer: @renderer
        )
      )
    end

    def call
      return "SKIPPED: evidence missing" unless File.file?(@evidence)

      data = Evidence.load(@evidence)
      validate_identity(data)
      return "SKIPPED: stale PR head" unless current_head == @head

      publish(data)
      "PUBLISHED"
    end

    def validate_request
      valid = @pull_request.positive? && !@run_id.empty? &&
              !@marker.empty? && !@artifact_name.empty?
      raise Error, "invalid RED publication identity" unless valid

      Validation.repository(@repository, "publication repository")
      Validation.revision(@head, "publication head")
    end

    def validate_identity(data)
      validate_revisions(data)
      validate_run(data.fetch("run"))
    end

    def validate_revisions(data)
      [data.fetch("suite"), data.fetch("change")].each do |item|
        valid = item.fetch("repository") == @repository &&
                item.fetch("revision") == @head
        raise Error, "evidence does not match the requested PR head" unless valid
      end
    end

    def validate_run(run)
      raise Error, "evidence run ID does not match" unless
        run.fetch("id").to_s == @run_id
    end

    def current_head
      @api.pull_request_head(@repository, @pull_request)
    end

    def publish(data)
      comments = @api.comments(@repository, @pull_request)
      archive_url = @archive.call(comments, data)
      body = comment_body(data, archive_url)
      matches = comments.select { |item| @matcher.call(item) }
      reconcile(matches, body)
    end

    def comment_body(data, archive_url)
      names = [RedCommentRenderer::REPRODUCER_ARTIFACT_NAME, @artifact_name]
      urls = @api.artifact_download_urls(@repository, @run_id, names)
      @renderer.render(
        data,
        head: @head,
        reproducer_url: urls[RedCommentRenderer::REPRODUCER_ARTIFACT_NAME],
        bundle_url: urls[@artifact_name],
        archive_url: archive_url
      )
    end

    def reconcile(matches, body)
      return create_comment(body) if matches.empty?

      existing, *duplicates = matches
      update_comment(existing, body)
      duplicates.each { |item| delete_comment(item) }
    end

    def create_comment(body)
      @api.create_comment(@repository, @pull_request, body)
    end

    def update_comment(item, body)
      @api.update_comment(@repository, item.fetch("id"), body)
    end

    def delete_comment(item)
      @api.delete_comment(@repository, item.fetch("id"))
    end
  end
end
