# frozen_string_literal: true

module AcceptanceKit
  # Builds the copy-pastable commands in RED proof comments.
  class RedCommentReproduction
    def initialize(artifact_name:)
      @artifact_name = artifact_name
    end

    def archive_commands(repository:, pull_request:, head:)
      url = "https://github.com/#{repository}/pull/#{pull_request}"
      archive_intro(url, head) + archive_execution(url, head)
    end

    def summary_commands(archive_url:, bundle_url:, repository:, run_id:)
      commands = []
      commands.concat(record_commands(archive_url)) if archive_url
      commands.concat(bundle_commands(repository, run_id)) if bundle_url
      commands
    end

    def links(reproducer_url:, bundle_url:, archive_url:)
      links = []
      append_link(links, "Permanent per-head reproduction record", archive_url)
      append_link(links, "Download compact Ruby reproducer", reproducer_url)
      append_link(links, "Download complete evidence bundle (ZIP)", bundle_url)
      return [] if links.empty?

      ["", "### Reproduce", *links, ""]
    end

    private

    def append_link(links, label, url)
      links << "- [#{label}](#{url})" if url
    end

    def install_command
      "gem install acceptance-kit -v \">= #{VERSION}\""
    end

    def archive_intro(url, head)
      [
        "", "### Reproduce this permanent record", "",
        "Install a compatible Acceptance Kit:", "",
        "~~~sh", install_command, "~~~", "",
        "Verify the record without executing it:", "",
        "~~~sh", record_command(url, head), "~~~", ""
      ]
    end

    def archive_execution(url, head)
      [
        "Execute the independently pinned RED proof:", "",
        "~~~sh", "#{record_command(url, head)} --yes", "~~~", "",
        "<details>", "<summary>Compact Ruby reproduction launcher</summary>", ""
      ]
    end

    def record_command(url, head)
      "acceptance-kit reproduce --record #{url} --head #{head}"
    end

    def record_commands(url)
      [
        "Verify the permanent record without executing it:", "",
        "~~~sh", install_command,
        "acceptance-kit reproduce --record #{url}", "~~~", "",
        "Replay the pinned RED proof:", "",
        "~~~sh",
        "acceptance-kit reproduce --record #{url} --yes", "~~~", ""
      ]
    end

    def bundle_commands(repository, run_id)
      [
        "Replay and compare the complete CI evidence bundle:", "",
        "~~~sh",
        "gh run download #{run_id} --repo #{repository} " \\
        "--name #{@artifact_name} --dir red-proof",
        "acceptance-kit reproduce --artifact-dir red-proof",
        "~~~", ""
      ]
    end

    private

    def install_command
      "gem install acceptance-kit -v \">= #{VERSION}\""
    end

    def archive_intro(url, head)
      [
        "", "### Reproduce this permanent record", "",
        "Install a compatible Acceptance Kit:", "",
        "~~~sh", install_command, "~~~", "",
        "Verify the record without executing it:", "",
        "~~~sh", record_command(url, head), "~~~", ""
      ]
    end

    def archive_execution(url, head)
      [
        "Execute the independently pinned RED proof:", "",
        "~~~sh", "#{record_command(url, head)} --yes", "~~~", "",
        "<details>", "<summary>Compact Ruby reproduction launcher</summary>", ""
      ]
    end

    def record_command(url, head)
      "acceptance-kit reproduce --record #{url} --head #{head}"
    end

    def record_commands(url)
      [
        "Verify the permanent record without executing it:", "",
        "~~~sh", install_command,
        "acceptance-kit reproduce --record #{url}", "~~~", "",
        "Replay the pinned RED proof:", "",
        "~~~sh",
        "acceptance-kit reproduce --record #{url} --yes", "~~~", ""
      ]
    end

    def bundle_commands(repository, run_id)
      [
        "Replay and compare the complete CI evidence bundle:", "",
        "~~~sh",
        "gh run download #{run_id} --repo #{repository} " \
        "--name #{@artifact_name} --dir red-proof",
        "acceptance-kit reproduce --artifact-dir red-proof",
        "~~~", ""
      ]
    end
  end
end
