# frozen_string_literal: true

require "fileutils"
require "shellwords"

module AcceptanceKit
  # Writes a standalone script that reproduces a proof with pinned inputs.
  module Reproducer
    module_function

    def write(root, options, manifest)
      number = MarkdownReport.pull_request_number(options.change_url)
      return unless number && options.kit_revision

      kit = Validation.revision(options.kit_revision, "Acceptance Kit revision")
      suite = manifest.fetch("suite").fetch("repository")
      format = EnvironmentSnapshot.git_format(root)
      raise Error, "unsupported suite Git object format" unless
        %w[sha1 sha256].include?(format)

      source = render(suite, number, options.base, options.head,
                      kit, options.manifest, format)
      path = File.expand_path("build/acceptance.red-reproduce.sh", root)
      FileUtils.mkdir_p(File.dirname(path))
      File.write(path, source)
      FileUtils.chmod(0o755, path)
      path
    end

    def render(suite, number, base, head, kit, manifest, format)
      kit_format = kit.length == 64 ? "sha256" : "sha1"
      values = {
        "SUITE_URL" => "https://github.com/#{suite}.git",
        "PULL_REQUEST_NUMBER" => number,
        "BASE_SHA" => base, "HEAD_SHA" => head,
        "KIT_SHA" => kit, "KIT_GIT_OBJECT_FORMAT" => kit_format,
        "MANIFEST_PATH" => manifest,
        "GIT_OBJECT_FORMAT" => format,
        "EXPECTED_RUBY" => RUBY_VERSION
      }
      assignments = values.map do |key, value|
        "#{key}=#{Shellwords.escape(value.to_s)}"
      end.join("\n")
      <<~SH
        #!/usr/bin/env bash
        set -Eeuo pipefail

        #{assignments}
        command -v git >/dev/null
        command -v ruby >/dev/null
        actual_ruby="$(ruby -e 'print RUBY_VERSION')"
        if [[ "$actual_ruby" != "$EXPECTED_RUBY" ]]; then
          echo "Expected Ruby $EXPECTED_RUBY; found $actual_ruby" >&2
          exit 1
        fi

        WORK_DIR="${ACCEPTANCE_REPRODUCE_DIR:-$(mktemp -d)}"
        mkdir -p "$WORK_DIR"
        KIT_DIR="$WORK_DIR/acceptance-kit"
        SUITE_DIR="$WORK_DIR/acceptance-suite"
        echo "Reproduction workspace: $WORK_DIR"
        echo "Pinned Acceptance Kit: $KIT_SHA"
        echo "Pinned suite head: $HEAD_SHA"

        git -c init.defaultObjectFormat="$KIT_GIT_OBJECT_FORMAT" \
          clone --no-checkout https://github.com/ch1c0t/acceptance-kit.git \
          "$KIT_DIR"
        git -C "$KIT_DIR" fetch origin "$KIT_SHA"
        git -C "$KIT_DIR" checkout --detach "$KIT_SHA"

        if [[ "$GIT_OBJECT_FORMAT" == "sha256" ]]; then
          git -c init.defaultObjectFormat=sha256 clone --no-checkout \
            "$SUITE_URL" "$SUITE_DIR"
        else
          git clone --no-checkout "$SUITE_URL" "$SUITE_DIR"
        fi
        git -C "$SUITE_DIR" fetch origin "refs/pull/$PULL_REQUEST_NUMBER/head"
        fetched_head="$(git -C "$SUITE_DIR" rev-parse FETCH_HEAD)"
        if [[ "$fetched_head" != "$HEAD_SHA" ]]; then
          echo "PR head changed: expected $HEAD_SHA, found $fetched_head" >&2
          exit 1
        fi
        git -C "$SUITE_DIR" fetch origin "$BASE_SHA"
        git -C "$SUITE_DIR" checkout --detach "$HEAD_SHA"
        actual_head="$(git -C "$SUITE_DIR" rev-parse HEAD)"
        test "$actual_head" = "$HEAD_SHA"

        ACCEPTANCE_KIT_REVISION="$KIT_SHA" \
          ruby "$KIT_DIR/bin/acceptance-kit" prove \
          --root "$SUITE_DIR" --manifest "$MANIFEST_PATH" \
          --base "$BASE_SHA" --head "$HEAD_SHA" \
          2>&1 | tee "$WORK_DIR/reproduction.log"
        echo "Reproduction logs: $WORK_DIR/reproduction.log"
      SH
    end
  end
end
