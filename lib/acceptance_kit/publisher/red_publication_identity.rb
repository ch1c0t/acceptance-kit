# frozen_string_literal: true

require "uri"

module AcceptanceKit
  # Validates the identity and source-archive URL for a RED publication.
  class RedPublicationIdentity
    def initialize(request)
      @request = request
      @pull_request = Integer(request.pull_request)
      @run_id = request.run_id.to_s
    end

    def validate_request
      valid = @pull_request.positive? && !@run_id.empty? &&
              !@request.marker.to_s.empty? &&
              !@request.artifact_name.to_s.empty?
      raise Error, "invalid RED publication identity" unless valid
      Validation.repository(@request.repository, "publication repository")
      Validation.revision(@request.head, "publication head")
    end

    def validate_evidence(data)
      validate_revisions(data)
      run = data.fetch("run")
      raise Error, "evidence run ID does not match" unless
        run.fetch("id").to_s == @run_id
      validate_source_archive_url(run)
    end

    private

    def validate_revisions(data)
      [data.fetch("suite"), data.fetch("change")].each do |item|
        valid = item.fetch("repository") == @request.repository &&
                item.fetch("revision") == @request.head
        raise Error, "evidence does not match the requested PR head" unless valid
      end
    end

    def validate_source_archive_url(run)
      return unless @request.source_archive_url

      tag = "acceptance-red-pr-#{@pull_request}-#{@request.head}-"             "#{@run_id}-#{run.fetch("attempt")}"
      uri = URI.parse(@request.source_archive_url)
      valid = uri.scheme == "https" && uri.host == "github.com"
      valid &&= uri.path == "/#{@request.repository}/releases/tag/#{tag}"
      raise Error, "source archive URL does not match the proof run" unless valid
    rescue URI::InvalidURIError
      raise Error, "invalid source archive URL"
    end
  end
end
