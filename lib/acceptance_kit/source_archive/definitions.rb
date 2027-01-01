# frozen_string_literal: true

module AcceptanceKit
  # Resolves exact source revisions included in the RED proof archive.
  class SourceArchiveDefinitions
    def initialize(options, cache)
      @root = File.expand_path(options.root)
      @kit_root = File.expand_path(options.kit_root)
      @factory = SourceArchiveSourceFactory.new(cache)
      @checkout = SourceArchiveCheckout.new(@root, @kit_root)
    end

    def call(manifest, evidence)
      suite = evidence.fetch("suite")
      kit = evidence.fetch("run").fetch("kit_revision")
      @checkout.validate(suite, kit, manifest)
      [suite_source(suite), kit_source(kit)] +
        implementation_sources(manifest, evidence)
    end

    private

    def suite_source(suite)
      repository = suite.fetch("repository")
      source("suites", repository, @factory.github_url(repository), @root,
             [suite.fetch("base_revision"), suite.fetch("revision")])
    end

    def kit_source(kit)
      repository = "ch1c0t/acceptance-kit"
      source("kit", repository, @factory.github_url(repository), @kit_root, [kit])
    end

    def implementation_sources(manifest, evidence)
      targets = manifest.fetch("proofs").to_h do |proof|
        [proof.fetch("id"), proof.fetch("known_bad")]
      end
      groups = group_implementations(evidence, targets)
      groups.map { |key, proofs| implementation_source(key, proofs) }
    end

    def group_implementations(evidence, targets)
      evidence.fetch("proofs").group_by do |proof|
        target = targets.fetch(proof.fetch("id"))
        validate_known_bad(target, proof)
        repository = target.fetch("repository")
        url = target.fetch("clone_url", @factory.github_url(repository))
        [repository, url]
      end
    end

    def validate_known_bad(target, proof)
      actual = proof.fetch("known_bad")
      valid = target.fetch("repository") == actual.fetch("repository")
      valid &&= target.fetch("revision") == actual.fetch("revision")
      raise Error, "known-bad source pins differ from evidence" unless valid
    end

    def implementation_source(key, proofs)
      repository, url = key
      revisions = proofs.map { |proof| proof.dig("known_bad", "revision") }
      path = @factory.cache_path(url, revisions.first)
      source("implementations", repository, url, path, revisions, bare: true)
    end

    def source(role, repository, url, path, revisions, bare: false)
      @factory.build(
        { role: role, repository: repository, url: url,
          path: path, revisions: revisions },
        bare: bare
      )
    end
  end
end
