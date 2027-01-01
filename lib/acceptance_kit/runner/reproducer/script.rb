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
        command -v flock >/dev/null
        actual_ruby="$(ruby -e 'print RUBY_VERSION')"
        if [[ "$actual_ruby" != "$EXPECTED_RUBY" ]]; then
          echo "Expected Ruby $EXPECTED_RUBY; found $actual_ruby" >&2
          exit 1
        fi

        CACHE_HOME="${ACCEPTANCE_KIT_CACHE_HOME:-${XDG_CACHE_HOME:-$HOME/.cache}/acceptance-kit}"
        STATE_HOME="${ACCEPTANCE_KIT_STATE_HOME:-${XDG_STATE_HOME:-$HOME/.local/state}/acceptance-kit}"
        REPOSITORIES="$CACHE_HOME/repositories"
        if [[ -n "${ACCEPTANCE_REPRODUCE_DIR:-}" ]]; then
          WORK_DIR="$ACCEPTANCE_REPRODUCE_DIR"
        else
          mkdir -p "$STATE_HOME/reproductions"
          WORK_DIR="$(mktemp -d "$STATE_HOME/reproductions/reproduction.XXXXXX")"
        fi
        mkdir -p "$WORK_DIR"
        KIT_DIR="$WORK_DIR/acceptance-kit"
        SUITE_DIR="$WORK_DIR/acceptance-suite"
        SUITE_OWNER="${SUITE_REPOSITORY%%/*}"
        SUITE_NAME="${SUITE_REPOSITORY#*/}"
        PR_REF="refs/acceptance-kit/pull-requests/$PULL_REQUEST_NUMBER/head"
        PR_SPEC="+refs/pull/$PULL_REQUEST_NUMBER/head:$PR_REF"
        PROOF_ARGS=()
        if [[ -n "${ACCEPTANCE_REPRODUCE_PROOF:-}" ]]; then
          PROOF_ARGS+=(--proof "$ACCEPTANCE_REPRODUCE_PROOF")
        fi
        RUN_ENV=("ACCEPTANCE_KIT_REVISION=$KIT_SHA"
          "ACCEPTANCE_CHANGE_URL=$CHANGE_URL"
          "ACCEPTANCE_KIT_CACHE_HOME=$CACHE_HOME"
          "ACCEPTANCE_KIT_STATE_HOME=$STATE_HOME")
        if [[ -n "$CHANGE_ID" ]]; then
          RUN_ENV+=("ACCEPTANCE_CHANGE_ID=$CHANGE_ID")
        fi
        echo "Reproduction workspace: $WORK_DIR"
        echo "Repository cache: $REPOSITORIES"
        echo "Pinned Acceptance Kit: $KIT_SHA"
        echo "Pinned suite head: $HEAD_SHA"

        cache_checkout() {
          local role="$1" owner="$2" name="$3" format="$4"
          local url="$5" revision="$6" worktree="$7"
          local refspec="${8:-}" expected_ref="${9:-}"
          local expected_sha="${10:-}" required_revision="${11:-}"
          local repo="$REPOSITORIES/$role/github.com/$owner/$name.$format.git"
          mkdir -p "$(dirname "$repo")" "$(dirname "$worktree")"
          (
            flock -x 9
            if [[ -L "$repo" ]]; then
              echo "Unsafe cached repository: $repo" >&2
              exit 1
            fi
            if [[ ! -e "$repo" ]]; then
              git init --bare --object-format="$format" "$repo"
              git --git-dir="$repo" remote add origin "$url"
            fi
            if [[ ! -d "$repo" ]]; then
              echo "Cached repository is not a directory: $repo" >&2
              exit 1
            fi
            actual_format="$(git --git-dir="$repo" rev-parse --show-object-format)"
            actual_remote="$(git --git-dir="$repo" remote get-url origin)"
            if [[ "$actual_format" != "$format" || "$actual_remote" != "$url" ]]; then
              echo "Cached repository identity differs: $repo" >&2
              exit 1
            fi
            if [[ -n "$refspec" ]]; then
              git --git-dir="$repo" fetch --no-tags origin "$refspec"
              actual_ref="$(git --git-dir="$repo" rev-parse --verify "$expected_ref^{commit}")"
              if [[ "$actual_ref" != "$expected_sha" ]]; then
                echo "PR head changed: expected $expected_sha, found $actual_ref" >&2
                exit 1
              fi
            fi
            for pin in "$revision" "$required_revision"; do
              [[ -n "$pin" ]] || continue
              if ! git --git-dir="$repo" cat-file -e "$pin^{commit}" 2>/dev/null; then
                git --git-dir="$repo" fetch --no-tags origin "$pin"
              fi
              git --git-dir="$repo" cat-file -e "$pin^{commit}"
              git --git-dir="$repo" update-ref "refs/acceptance-kit/revisions/$pin" "$pin"
            done
            if [[ -e "$worktree" || -L "$worktree" ]]; then
              echo "Reproduction worktree already exists: $worktree" >&2
              exit 1
            fi
            git --git-dir="$repo" worktree add --detach "$worktree" "$revision"
          ) 9>"$repo.lock"
        }

        cache_checkout kit ch1c0t acceptance-kit "$KIT_GIT_OBJECT_FORMAT" \
          https://github.com/ch1c0t/acceptance-kit.git "$KIT_SHA" "$KIT_DIR"
        cache_checkout suites "$SUITE_OWNER" "$SUITE_NAME" "$GIT_OBJECT_FORMAT" \
          "$SUITE_URL" "$HEAD_SHA" "$SUITE_DIR" "$PR_SPEC" "$PR_REF" \
          "$HEAD_SHA" "$BASE_SHA"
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
