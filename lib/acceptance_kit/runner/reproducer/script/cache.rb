# frozen_string_literal: true

module AcceptanceKit
  # Renders shell helpers for serialized bare-repository cache access.
  class ReproductionCacheScript
    def self.render
      <<~SH
        cache_checkout() {
          local role="$1" owner="$2" name="$3" format="$4"
          local url="$5" revision="$6" worktree="$7"
          local refspec="${8:-}" expected_ref="${9:-}"
          local expected_sha="${10:-}" required_revision="${11:-}"
          local repo="$REPOSITORIES/$role/https-github.com/$owner/$name.$format.git"
          mkdir -p "$(dirname "$repo")" "$(dirname "$worktree")"
          (
            flock -x 9
            if [[ -L "$repo" ]]; then
              echo "Unsafe cached repository: $repo" >&2
              exit 1
            fi
            initialize_cache "$repo" "$format" "$url"
            verify_cache "$repo" "$format" "$url"
            verify_pull_ref "$repo" "$refspec" "$expected_ref" "$expected_sha"
            pin_revisions "$repo" "$revision" "$required_revision"
            add_cached_worktree "$repo" "$worktree" "$revision"
          ) 9>"$repo.lock"
        }

        initialize_cache() {
          local repo="$1" format="$2" url="$3"
          if [[ ! -e "$repo" ]]; then
            git init --bare --object-format="$format" "$repo"
            git --git-dir="$repo" remote add origin "$url"
          fi
        }

        verify_cache() {
          local repo="$1" format="$2" url="$3"
          [[ -d "$repo" ]] || {
            echo "Cached repository is not a directory: $repo" >&2
            return 1
          }
          actual_format="$(git --git-dir="$repo" rev-parse --show-object-format)"
          actual_remote="$(git --git-dir="$repo" remote get-url origin)"
          if [[ "$actual_format" != "$format" || "$actual_remote" != "$url" ]]; then
            echo "Cached repository identity differs: $repo" >&2
            return 1
          fi
        }

        verify_pull_ref() {
          local repo="$1" refspec="$2" ref="$3" expected="$4"
          [[ -n "$refspec" ]] || return 0
          git --git-dir="$repo" fetch --no-tags origin "$refspec"
          actual="$(git --git-dir="$repo" rev-parse --verify "$ref^{commit}")"
          if [[ "$actual" != "$expected" ]]; then
            echo "PR head changed: expected $expected, found $actual" >&2
            return 1
          fi
        }

        pin_revisions() {
          local repo="$1" first="$2" second="$3"
          local pin
          for pin in "$first" "$second"; do
            [[ -n "$pin" ]] || continue
            if ! git --git-dir="$repo" cat-file -e "$pin^{commit}" 2>/dev/null; then
              git --git-dir="$repo" fetch --no-tags origin "$pin"
            fi
            git --git-dir="$repo" cat-file -e "$pin^{commit}"
            git --git-dir="$repo" update-ref "refs/acceptance-kit/revisions/$pin" "$pin"
          done
        }

        add_cached_worktree() {
          local repo="$1" worktree="$2" revision="$3"
          if [[ -e "$worktree" || -L "$worktree" ]]; then
            echo "Reproduction worktree already exists: $worktree" >&2
            return 1
          fi
          git --git-dir="$repo" worktree add --detach "$worktree" "$revision"
        }
      SH
    end
  end
end
