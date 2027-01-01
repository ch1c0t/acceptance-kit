# frozen_string_literal: true

require "uri"

module AcceptanceKit
  # Creates safe source descriptors for the immutable archive index.
  class SourceArchiveSourceFactory
    def initialize(cache)
      @cache = cache
    end

    def build(values, bare: false)
      url = validate_url(values.fetch(:url))
      revisions = values.fetch(:revisions).uniq
      formats = revisions.map { |revision| object_format(revision) }.uniq
      raise Error, "source revisions use different Git formats" unless
        formats.one?

      values.transform_keys(&:to_s).merge(
        "url" => url, "revisions" => revisions,
        "object_format" => formats.first, "bare" => bare
      )
    end

    def github_url(repository)
      "https://github.com/#{repository}.git"
    end

    def cache_path(url, revision)
      validate_url(url)
      @cache.repository_path("implementations", url, object_format(revision))
    end

    def object_format(revision)
      revision.length == 64 ? "sha256" : "sha1"
    end

    private

    def validate_url(value)
      uri = URI.parse(value)
      safe = %w[https ssh].include?(uri.scheme) && uri.host
      safe &&= uri.query.nil? && uri.fragment.nil?
      safe &&= uri.password.nil?
      safe &&= uri.user.nil? || (uri.scheme == "ssh" && uri.user == "git")
      raise Error, "source URL contains unsupported credentials or parameters" unless safe

      value
    rescue URI::InvalidURIError
      raise Error, "source URL is invalid"
    end
  end
end
