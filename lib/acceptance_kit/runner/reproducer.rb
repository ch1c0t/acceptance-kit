# frozen_string_literal: true

require "digest"
require "fileutils"
require "json"
require "shellwords"
require_relative "report/formatting"

module AcceptanceKit
  # Writes a standalone script that reproduces a proof with pinned inputs.
  module Reproducer
    module_function

    Inputs = Struct.new(
      :suite, :number, :base, :head, :kit, :manifest, :format,
      :change_id, :change_url, keyword_init: true
    )

    def write(root, options, manifest)
      input = inputs(root, options, manifest)
      return unless input

      path = File.expand_path("build/acceptance.red-reproduce.sh", root)
      write_script(path, render(input))
      write_metadata(path, input)
      path
    end

    def inputs(root, options, manifest)
      number = ReportFormatting.pull_request_number(options.change_url)
      return unless number && options.kit_revision

      kit = Validation.revision(options.kit_revision, "Acceptance Kit revision")
      Inputs.new(
        suite: manifest.fetch("suite").fetch("repository"), number: number,
        base: options.base, head: options.head, kit: kit,
        manifest: options.manifest, format: git_format(root),
        change_id: options.change_id, change_url: options.change_url
      )
    end

    def git_format(root)
      format = EnvironmentSnapshot.git_format(root)
      valid = %w[sha1 sha256].include?(format)
      raise Error, "unsupported suite Git object format" unless valid

      format
    end

    def write_script(path, source)
      FileUtils.mkdir_p(File.dirname(path))
      File.write(path, source)
      FileUtils.chmod(0o755, path)
    end

    def write_metadata(path, input)
      metadata = {
        "schema" => "acceptance.red.reproduction.v1",
        "suite_repository" => input.suite,
        "pull_request" => input.number.to_i,
        "base_revision" => input.base,
        "head_revision" => input.head,
        "kit_revision" => input.kit,
        "git_object_format" => input.format,
        "kit_git_object_format" =>
          input.kit.length == 64 ? "sha256" : "sha1",
        "change_id" => input.change_id,
        "change_url" => input.change_url,
        "ruby_version" => RUBY_VERSION,
        "script_sha256" => Digest::SHA256.file(path).hexdigest
      }
      target = path.sub(/acceptance\.red-reproduce\.sh\z/,
                        "acceptance.red-reproduction.json")
      File.write(target, "#{JSON.pretty_generate(metadata)}\n")
    end

    def render(input)
      assignments = assignments(input)
      script(assignments)
    end

    def assignments(input)
      assignment_values(input).map do |key, value|
        "#{key}=#{Shellwords.escape(value.to_s)}"
      end.join("\n")
    end

    def assignment_values(input)
      kit_format = input.kit.length == 64 ? "sha256" : "sha1"
      {
        "SUITE_URL" => "https://github.com/#{input.suite}.git",
        "PULL_REQUEST_NUMBER" => input.number, "BASE_SHA" => input.base,
        "HEAD_SHA" => input.head, "KIT_SHA" => input.kit,
        "KIT_GIT_OBJECT_FORMAT" => kit_format,
        "MANIFEST_PATH" => input.manifest, "GIT_OBJECT_FORMAT" => input.format,
        "CHANGE_ID" => input.change_id, "CHANGE_URL" => input.change_url,
        "EXPECTED_RUBY" => RUBY_VERSION
      }
    end

    def script(assignments)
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
        PROOF_ARGS=()
        if [[ -n "${ACCEPTANCE_REPRODUCE_PROOF:-}" ]]; then
          PROOF_ARGS+=(--proof "$ACCEPTANCE_REPRODUCE_PROOF")
        fi
        RUN_ENV=("ACCEPTANCE_KIT_REVISION=$KIT_SHA"
          "ACCEPTANCE_CHANGE_URL=$CHANGE_URL")
        if [[ -n "$CHANGE_ID" ]]; then
          RUN_ENV+=("ACCEPTANCE_CHANGE_ID=$CHANGE_ID")
        fi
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

        env "${RUN_ENV[@]}" \
          ruby "$KIT_DIR/bin/acceptance-kit" prove \
          --root "$SUITE_DIR" --manifest "$MANIFEST_PATH" \
          --base "$BASE_SHA" --head "$HEAD_SHA" \
          "${PROOF_ARGS[@]}" \
          2>&1 | tee "$WORK_DIR/reproduction.log"
        echo "Reproduction logs: $WORK_DIR/reproduction.log"
      SH
    end
  end
end
