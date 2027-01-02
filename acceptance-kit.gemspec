# frozen_string_literal: true

require_relative "lib/acceptance_kit/version"

Gem::Specification.new do |spec|
  spec.name = "acceptance-kit"
  spec.version = AcceptanceKit::VERSION
  spec.summary = "Reusable contracts and proof execution for acceptance tests"
  spec.description = <<~DESCRIPTION
    Acceptance Kit provides reusable contracts, proof execution,
    and evidence publication for black-box acceptance testing.
  DESCRIPTION
  spec.authors = ["ch1c0t"]
  spec.licenses = nil
  spec.homepage = "https://github.com/ch1c0t/acceptance-kit"
  spec.metadata = { "source_code_uri" => spec.homepage }
  spec.required_ruby_version = ">= 4.0"
  spec.files = Dir.chdir(__dir__) do
    Dir.glob("{exe,lib,schemas}/**/*").select do |path|
      File.file?(path)
    end + ["README.md"]
  end
  spec.bindir = "exe"
  spec.executables = ["acceptance-kit"]
  spec.require_paths = ["lib"]
end
