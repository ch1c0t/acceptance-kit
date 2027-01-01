# frozen_string_literal: true

require "digest"
require "uri"

module AcceptanceKit
  # Maps a repository role and remote to a safe, stable cache path.
  class RepositoryCachePath
    def initialize(root)
      @root = root
    end

    def call(role, url, format)
      identity = identity(url)
      segments = identity[1...-1]
      File.join(@root, role, identity.first, *segments,
                "#{identity.last}.#{format}.git")
    end

    private

    def identity(url)
      Validation.string(url, "repository URL")
      scp = scp_identity(url)
      return scp if scp

      uri = URI.parse(url)
      return local_identity(url) if uri.scheme == "file"

      remote_identity(uri)
    rescue URI::InvalidURIError
      raise Error, "invalid repository URL"
    end

    def scp_identity(url)
      match = %r{\A(?:[^@/]+@)?([^:/]+):(.+)\z}.match(url)
      return unless match && !url.include?("://")

      remote_segments("ssh-#{match[1]}", match[2])
    end

    def local_identity(url)
      ["local", Digest::SHA256.hexdigest(url)]
    end

    def remote_identity(uri)
      valid = %w[https http ssh git].include?(uri.scheme) && uri.host
      valid &&= uri.userinfo.nil? && uri.query.nil? && uri.fragment.nil?
      raise Error, "invalid repository URL" unless valid

      remote_segments("#{uri.scheme}-#{uri.host}", uri.path)
    end

    def remote_segments(host, path)
      parts = path.split("/").reject(&:empty?)
      parts[-1] = parts.last.sub(/\.git\z/, "") unless parts.empty?
      raise Error, "repository URL has no repository path" if parts.empty?

      [safe_segment(host.downcase),
       *parts.map { |part| safe_segment(part) }]
    end

    def safe_segment(value)
      segment = value.gsub(/[^A-Za-z0-9._-]/, "-")
      raise Error, "invalid repository URL path" if
        segment.empty? || %w[. ..].include?(segment)

      segment
    end
  end
end
