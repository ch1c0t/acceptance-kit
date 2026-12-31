# frozen_string_literal: true

require "uri"

module AcceptanceKit
  # Provides escaping and identifier formatting for Markdown proof reports.
  module ReportFormatting
    module_function

    def pull_request_number(url)
      uri = URI.parse(url.to_s)
      match = uri.path.match(%r{\A/[^/]+/[^/]+/pull/(\d+)\z})
      match[1] if uri.host == "github.com" && match
    rescue URI::InvalidURIError
      nil
    end

    def slug(value)
      value.gsub(/[^a-z0-9._-]/i, "-")
    end

    def inline(value)
      mark = 96.chr
      escaped = value.to_s.gsub(mark, "\\#{mark}").gsub("\n", " ")
      "#{mark}#{escaped}#{mark}"
    end
  end
end
