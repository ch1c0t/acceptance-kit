# frozen_string_literal: true

# Minimal Net::HTTP replacement for comment-fetcher tests.
class ReproductionRecordFakeHTTP
  Response = Struct.new(:code, :body)
  attr_reader :last_request

  def initialize(body, code: "200")
    @body = body
    @code = code
  end

  def start(host, port, **_options)
    raise "wrong GitHub host" unless host == "api.github.com"
    raise "wrong HTTPS port" unless port == 443

    yield self
  end

  def request(value)
    @last_request = value
    Response.new(@code, @body)
  end
end
