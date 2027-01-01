# frozen_string_literal: true

require "uri"
require_relative "../evidence"
require_relative "red_comment_renderer"
require_relative "red_comment_matcher"

module AcceptanceKit
  # Publishes immutable proof-run records and a mutable latest-status comment.
  class RedPublisher
    MARKER = "<!-- acceptance-kit-red-proof -->"
    ARCHIVE_MARKER = "<!-- acceptance-kit-red-proof-record:"
    DEFAULT_ARTIFACT_NAME = "acceptance-kit-red-proof"
    Request = Struct.new(
      :api, :repository, :pull_request, :head, :run_id, :evidence, :report,
      :marker, :artifact_name, :reproducer, :source_archive_url,
      keyword_init: true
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
      @reproducer = request.reproducer || default_reproducer
      @source_archive_url = request.source_archive_url
    end

    def default_reproducer
      path = File.join(File.dirname(@evidence), "acceptance.red-reproduce.rb")
      path if File.file?(path)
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
      validate_source_archive_url(data)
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

    def validate_source_archive_url(data)
      return unless @source_archive_url

      run = data.fetch("run")
      tag = "acceptance-red-pr-#{@pull_request}-#{@head}-" \
            "#{@run_id}-#{run.fetch("attempt")}"
      uri = URI.parse(@source_archive_url)
      expected = "/#{@repository}/releases/tag/#{tag}"
      valid = uri.scheme == "https" && uri.host == "github.com" &&
              uri.path == expected
      raise Error, "source archive URL does not match the proof run" unless valid
    rescue URI::InvalidURIError
      raise Error, "invalid source archive URL"
    end

    def current_head
      @api.pull_request_head(@repository, @pull_request)
    end

    def publish(data)
      comments = @api.comments(@repository, @pull_request)
      archive_url = publish_archive_comment(comments, data)
      body = comment_body(data, archive_url)
      matches = comments.select { |item| @matcher.call(item) }
      reconcile(matches, body)
    end

    def publish_archive_comment(comments, data)
      return unless @reproducer && File.file?(@reproducer)

      marker = archive_marker(data)
      metadata = validate_reproducer(data)
      body = @renderer.render_archive(
        data, head: @head, marker: marker, script: @reproducer,
        script_sha256: metadata.fetch("script_sha256"),
        source_archive_url: @source_archive_url,
        source_archive_sha256: metadata["source_archive_sha256"]
      )
      existing = comments.find do |item|
        bot_comment?(item) && item.fetch("body", "").include?(marker)
      end
      if existing
        unless existing.fetch("body", "") == body
          raise Error, "immutable proof-run comment differs"
        end
        return comment_url(existing)
      end

      comment_url(@api.create_comment(@repository, @pull_request, body))
    end

    def archive_marker(data)
      attempt = data.fetch("run").fetch("attempt")
      "#{ARCHIVE_MARKER}#{@head}:#{@run_id}:#{attempt} -->"
    end

    def validate_reproducer(data)
      directory = File.dirname(@reproducer)
      metadata = File.join(directory, "acceptance.red-reproduction.json")
      archive = File.join(directory, "acceptance.red-source-archive.tar.gz")
      source_archive = File.file?(archive) ? archive : nil
      if @source_archive_url && !source_archive
        raise Error, "pinned source archive is missing"
      end
      ReproductionMetadata.new(metadata, data, @reproducer,
                               source_archive).call
      JSON.parse(File.read(metadata))
    end

    def bot_comment?(item)
      item.fetch("user", {}).fetch("login", "") == "github-actions[bot]"
    end

    def comment_url(item)
      return item["html_url"] if item && item["html_url"]

      id = item && item["id"]
      "https://github.com/#{@repository}/pull/#{@pull_request}#issuecomment-#{id}"
    end

    def comment_body(data, archive_url)
      urls = artifact_urls
      @renderer.render(
        data,
        head: @head,
        reproducer_url: urls[RedCommentRenderer::REPRODUCER_ARTIFACT_NAME],
        bundle_url: urls[@artifact_name],
        archive_comment_url: archive_url,
        source_archive_url: @source_archive_url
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
