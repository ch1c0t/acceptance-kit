# frozen_string_literal: true

module AcceptanceKit
  # Embeds the same cache implementation used by the installed Kit.
  class ReproductionCacheSource
    ROOT = File.expand_path("../../../../..", __dir__)
    SOURCES = %w[
      lib/acceptance_kit/validation.rb
      lib/acceptance_kit/repository_cache/path.rb
      lib/acceptance_kit/repository_cache/git.rb
      lib/acceptance_kit/repository_cache/bare_repository.rb
      lib/acceptance_kit/repository_cache.rb
      lib/acceptance_kit/runner/reproducer/script/archive.rb
      lib/acceptance_kit/runner/reproducer/script/source_cache.rb
      lib/acceptance_kit/runner/reproducer/script/archive.rb
      lib/acceptance_kit/runner/reproducer/script/runner.rb
    ].freeze

    def self.render
      SOURCES.map { |path| source(path) }.join("\n\n")
    end

    def self.source(path)
      File.readlines(File.join(ROOT, path)).reject do |line|
        line.start_with?("require_relative ")
      end.join
    end
  end
end
