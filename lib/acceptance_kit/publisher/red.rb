# frozen_string_literal: true

require_relative "../evidence"
require_relative "../reproduction_bundle/metadata"
require_relative "red_comment_renderer"
require_relative "red_comment_matcher"

module AcceptanceKit
  # Publishes validated RED evidence and append-only per-head records.
  class RedPublisher
    MARKER = "<!-- acceptance-kit-red-proof -->"
    ARCHIVE_MARKER_PREFIX = "<!-- acceptance-kit-red-proof-head:"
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
      @renderer = RedCommentRenderer.new(marker: @marker, report: request.report)
      @matcher = RedCommentMatcher.new(marker: @marker)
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
      archive_url = publish_archive(comments, data)
      body = comment_body(data, archive_url)
      matches = comments.select { |item| @matcher.call(item) }
      reconcile(matches, body)
    end

    def publish_archive(comments, data)
      path = reproducer_path
      return unless File.file?(path) || File.symlink?(path)

      digest = validate_reproducer(path, data)
      matcher = RedCommentMatcher.new(
        marker: archive_marker, legacy: false
      )
      existing = comments.find { |item| matcher.call(item) }
      return comment_url(existing) if existing

      body = @renderer.render_archive(
        data, head: @head, marker: archive_marker,
        reproducer: File.read(path), reproducer_sha256: digest
      )
      return unless body

      comment_url(create_comment(body))
    end

    def reproducer_path
      File.join(
        File.dirname(@evidence), RedCommentRenderer::REPRODUCER_ARTIFACT_NAME
      )
    end

    def validate_reproducer(path, data)
      raise Error, "unsafe reproduction script file" unless
        File.file?(path) && !File.symlink?(path)

      metadata = File.join(
        File.dirname(path), RedCommentRenderer::METADATA_FILE_NAME
      )
      raise Error, "missing reproduction metadata" unless
        File.file?(metadata) && !File.symlink?(metadata)

      number = ReproductionMetadata.new(metadata, data, path).call
      raise Error, "reproduction pull request differs" unless
        number == @pull_request

      Digest::SHA256.file(path).hexdigest
    end

    def archive_marker
      "#{ARCHIVE_MARKER_PREFIX}#{@head} -->"
    end

    def comment_url(item)
      return item.fetch("html_url") if item["html_url"]

      "https://github.com/#{@repository}/pull/#{@pull_request}" \
        "#issuecomment-#{item.fetch("id")}"
    end

    def comment_body(data, archive_url)
      urls = artifact_urls
      @renderer.render(
        data,
        head: @head,
        reproducer_url: urls[RedCommentRenderer::REPRODUCER_ARTIFACT_NAME],
        bundle_url: urls[@artifact_name],
        archive_url: archive_url
      )
    end

    def artifact_urls
      names = [RedCommentRenderer::REPRODUCER_ARTIFACT_NAME, @artifact_name]
      @api.artifact_download_urls(@repository, @run_id, names)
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
