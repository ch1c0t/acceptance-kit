# frozen_string_literal: true

require "rubygems/version"

module AcceptanceKit
  # Binds comment metadata and descriptor pins to one pull request.
  class ReproductionRecordIdentity
    def initialize(locator, record)
      @locator = locator
      @record = record
    end

    def call(descriptor)
      verify_suite(descriptor)
      verify_sources(descriptor)
      verify_runtime(descriptor)
    end

    private

    def verify_suite(descriptor)
      valid = @record.head == descriptor.fetch("head_sha")
      valid &&= descriptor.fetch("suite_repository") == @locator.repository
      valid &&= descriptor.fetch("pull_request_number") == @locator.pull_request
      url = "https://github.com/#{@locator.repository}/pull/#{@locator.pull_request}"
      valid &&= descriptor.fetch("change_url") == url
      raise Error, "record identity differs from reproduction descriptor" unless
        valid
    end

    def verify_sources(descriptor)
      suite = "https://github.com/#{@locator.repository}.git"
      kit = "https://github.com/ch1c0t/acceptance-kit.git"
      raise Error, "record suite URL is not canonical" unless
        descriptor.fetch("suite_url") == suite

      raise Error, "record Kit URL is not canonical" unless
        descriptor.fetch("kit_url") == kit
    end

    def verify_runtime(descriptor)
      expected = descriptor.fetch("expected_ruby")
      raise Error, "expected Ruby #{expected}; found #{RUBY_VERSION}" unless
        expected == RUBY_VERSION

      minimum = Gem::Version.new(descriptor.fetch("minimum_gem_version"))
      raise Error, "install acceptance-kit >= #{minimum}" if
        Gem::Version.new(VERSION) < minimum
    end
  end
end
