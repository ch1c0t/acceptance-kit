# frozen_string_literal: true

module AcceptanceKit
  # Renders the pinned standalone RED proof reproduction shell script.
  class ReproductionScript
    def self.render(assignments)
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

        WORK_DIR="\${ACCEPTANCE_REPRODUCE_DIR:-$(mktemp -d)}"
        mkdir -p "$WORK_DIR"
        KIT_DIR="$WORK_DIR/acceptance-kit"
        SUITE_DIR="$WORK_DIR/acceptance-suite"
        PROOF_ARGS=()
        if [[ -n "\${ACCEPTANCE_REPRODUCE_PROOF:-}" ]]; then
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

        env "\${RUN_ENV[@]}" \
          ruby "$KIT_DIR/bin/acceptance-kit" prove \
          --root "$SUITE_DIR" --manifest "$MANIFEST_PATH" \
          --base "$BASE_SHA" --head "$HEAD_SHA" \
          "\${PROOF_ARGS[@]}" \
          2>&1 | tee "$WORK_DIR/reproduction.log"
        echo "Reproduction logs: $WORK_DIR/reproduction.log"
      SH
    end
  end
end
