# frozen_string_literal: true

require "open3"

module AcceptanceKit
  # A stable Action release and its immutable Git revision.
  ActionRelease = Struct.new(:version, :revision, keyword_init: true)

  # Resolves the newest stable tag for a requested Action major version.
  class ActionRevisionResolver
    VERSION = /\Av?(\d+)\.(\d+)\.(\d+)\z/

    def resolve(repository, major)
      refs = remote_refs(repository)
      version, reference = latest_release(refs, repository, major)
      revision = refs["#{reference}^{}"] || refs.fetch(reference)
      Validation.revision(revision, "resolved Action revision")
      ActionRelease.new(version: version, revision: revision)
    end

    private

    def remote_refs(repository)
      url = remote_url(repository)
      output, error, status = Open3.capture3(
        "git", "ls-remote", "--tags", url
      )
      raise Error, "cannot list tags for #{repository}: #{error.strip}" unless
        status.success?

      output.each_line.to_h do |line|
        sha, name = line.strip.split("\t", 2)
        [name, sha]
      end
    end

    def remote_url(repository)
      return repository if repository.include?("://") ||
                           repository.start_with?("/")

      "https://github.com/#{repository}.git"
    end

    def latest_release(refs, repository, major)
      selected = versioned_tags(refs, major).max_by(&:first)
      raise Error, "no stable release for #{repository} major #{major}" unless
        selected

      selected.drop(1)
    end

    def versioned_tags(refs, major)
      refs.keys.filter_map do |reference|
        tag = stable_tag(reference)
        next unless tag

        match = VERSION.match(tag)
        next unless match && match[1].to_i == major

        [match.captures.map(&:to_i), tag, reference]
      end
    end

    def stable_tag(reference)
      return unless reference.start_with?("refs/tags/")
      return if reference.end_with?("^{}")

      reference.delete_prefix("refs/tags/")
    end
  end
end
