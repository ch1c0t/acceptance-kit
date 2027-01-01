# Acceptance Kit

Acceptance Kit provides reusable contracts, proof execution, and evidence
publication for black-box acceptance testing across projects and languages.

Ruby 4.0 or newer is required.

## Select the Kit revision

Every suite declares the executable Kit revision in `.acceptance-kit.yml`:

```yaml
acceptance_kit:
  revision: <KIT_SHA>
```

The revision must be a full immutable Git commit SHA. Both SHA-1 and SHA-256
revisions are supported. The RED reusable workflow reads this field from the
proposed suite revision and checks out that exact Kit commit before running
proofs. Manifest validation also checks out the selected revision.

The publisher deliberately does something different: it checks out the suite's
default branch, reads `acceptance_kit.revision` from that trusted configuration,
and only then checks out Kit publisher code. It never selects executable
publisher code from a PR checkout or a downloaded artifact. A bootstrap
fallback is available for the one-time migration from manifests that do not
yet contain `acceptance_kit.revision`.

After the bootstrap workflows have been adopted, upgrading Acceptance Kit
requires changing only `acceptance_kit.revision` in `.acceptance-kit.yml`.
The workflow references remain pinned to their stable bootstrap commit; they
are not the version of the Kit implementation being run.

## Install the gem

Build and install the packaged CLI:

```sh
gem build acceptance-kit.gemspec
gem install ./acceptance-kit-0.1.0.gem
acceptance-kit validate-manifest .acceptance-kit.yml
```

The gem has no runtime gem dependencies. Its executable is installed as
`acceptance-kit`; the checkout's `bin/acceptance-kit` remains available
for development.

## Develop and lint

Install the locked development dependencies and run RuboCop:

```sh
bundle install
bundle exec rubocop
```

RuboCop and RuboCop Minitest are development-only dependencies and are not
included in the gem's runtime dependencies. The Minitest extension checks
test-specific assertion practices. New cops remain disabled until explicitly
enabled, avoiding automatic policy expansion on dependency updates.

## Upgrade the Kit and GitHub Actions

Run the Kit CLI from the acceptance-suite root. The executable can be in a
separate checkout:

```sh
/path/to/acceptance-kit/bin/acceptance-kit upgrade --to main
```

One invocation resolves the selected Kit ref to a single immutable commit and
updates every reference to that revision:

- `acceptance_kit.revision` in `.acceptance-kit.yml`.
- Reusable Kit workflows referenced by `jobs.<job>.uses`.
- `fallback-kit-ref` inputs supplied to those reusable Kit workflows.

The publisher fallback is kept identical to the selected Kit revision so its bootstrap and manifest-selected implementation cannot drift.

The command also updates third-party Actions in workflow steps. Each Action is
resolved to the newest stable release within its existing major version and
rewritten as a full commit SHA with a version comment. Local reusable workflow
references and reusable workflows from other repositories remain unchanged.

The command previews the complete set of changes, validates the manifest and
workflow YAML, and then applies the changes as one transaction. It refuses to
overwrite locally modified files, preserves YAML formatting and comments, and
does not commit or push. For a Kit fork, pass `--repository OWNER/REPO`; its
reusable workflow references are upgraded along with the manifest.

The `--to REF` option accepts a branch, tag, or full commit SHA in the selected
Kit repository. It is required for every upgrade.
The former `--only-kit` and `--only-actions` flags are not supported; use the complete upgrade to keep all pinned references consistent.
Repeating the command for an unchanged target is idempotent and reports `No updates available.`

## Validate contracts

```sh
bin/acceptance-kit validate-manifest .acceptance-kit.yml
bin/acceptance-kit validate-evidence build/acceptance.red-evidence.json
```

## Run RED proofs locally

Check out the exact suite head and provide its base and head commit IDs:

```sh
bin/acceptance-kit prove \
  --root . \
  --manifest .acceptance-kit.yml \
  --base "$BASE_SHA" \
  --head "$HEAD_SHA"
```

The generated report includes clickable links to each known-bad revision,
test paths, expected and observed diagnostics, and the command configuration.
For a pull-request run with an immutable Kit revision, the runner also creates
`build/acceptance.red-reproduce.rb`. New runs create a pinned source archive
with Git bundles for the suite base/head, selected Kit commit, and every
known-bad implementation revision. The standalone Ruby script verifies the
archive's SHA-256, imports those objects into its normal repository caches,
and replays without fetching the mutable pull-request ref. It requires Git
and the exact Ruby version recorded in the original environment snapshot.
The script embeds the repository-cache and archive-import source; it uses
Ruby argument arrays and `File#flock`, with no installed gem, Bash, or
external `flock` command. Older reproduction scripts without an archive
still fetch and verify the original PR-head ref.

Set `ACCEPTANCE_KIT_REVISION` to the exact immutable Kit commit used by CI
when running locally so the evidence records the same tool revision.

The current checkout must equal `--head`. The runner compares base to head,
selects proofs for changed acceptance tests, and runs all proofs when configured
shared-support or manifest paths change. A changed test without a registered
proof fails. Unrelated changes produce a successful no-op and remove stale
evidence.

The proof manifest contains a `runner` block. Its command is an argv array,
not a shell string. The special argument `{tests}` expands to selected test
paths as separate arguments. `{report}` expands to the per-proof JSON report
path; `{artifact}` expands to the built known-bad executable. Environment
values support `{artifact}` and `{report}` substitutions.

Optional `runner.setup` is a list of argv arrays run once in the suite root
before selected proofs. Use it for suite dependencies, for example
`[[ "bundle", "install" ]]`. Known-bad fixture `prepare` and `build`
commands run in the fixture checkout. Commands are never passed through an
implicit shell.

The first report adapter is `rspec-json-v1`. It checks process exit status,
RSpec example and failure counts, and every expected diagnostic fragment.
Other test frameworks can be added as report adapters without changing
fixture preparation or changed-test selection.

Known-bad fixture targets use immutable commit IDs. Optional `clone_url`
permits non-GitHub Git servers; when omitted, the runner uses the GitHub clone
URL for the declared `owner/repository`. Fixture binaries are cached by target
within one runner invocation. Git object format is selected from the pinned
revision, so SHA-1 and SHA-256 known-bad repositories can be cloned
independently of the suite's format. Bare implementation repositories are
cached across runner invocations; each proof run builds its executable in a
new isolated worktree, so compiled binaries and mutable build output are not
shared between runs.

The runner writes:

- `build/acceptance.red-evidence.json`: authoritative machine-readable
  proof results.
- `build/acceptance.red-report.md`: reviewer-oriented proof report and
  reproduction instructions.
- `build/acceptance.red-reproduce.rb`: executable reproduction entrypoint
  for pull-request proofs with a pinned Kit revision.
- `build/acceptance.red-reproduction.json`: revision pins and SHA-256
  digests for the reproduction script and source archive.
- `build/acceptance.red-source-archive.tar.gz`: pinned Git bundles for the
  suite, Acceptance Kit, and known-bad implementation revisions.
- `build/acceptance-proof-work/environment.txt`: Ruby, Git, and toolchain
  version snapshot. It deliberately excludes arbitrary process environment
  variables.
- `build/acceptance-proof-work/logs/`: complete fixture, setup, and test
  command output.
- `build/acceptance-proof-work/reports/`: raw RSpec JSON reports.
- `build/acceptance-proof-work/diagnostics.json`: index of the diagnostic
  files produced for each proof.

The reusable RED workflow uploads the complete evidence bundle and a separate
Ruby reproducer artifact for 30 days. These are convenient downloads, not the
long-term record. The publisher creates a GitHub Release per workflow run and
attempt in the suite repository. It contains the source archive, standalone
reproducer, metadata, evidence, report, complete diagnostic bundle, and a
SHA-256 manifest. The release identifier includes the PR number, tested head,
workflow run ID, and attempt. Retries verify the already-published core files
and leave the original bundle untouched.

The PR receives an append-only proof-run comment for each workflow run and
attempt. It contains the full Ruby reproducer source, its SHA-256, the suite
base/head pins, the selected Kit and known-bad revisions, and a link to the
Release. A separate summary comment is updated to point at the latest record.

Enable GitHub's **immutable releases** setting in the suite repository to make
release tags and assets write-once. Without that setting, a Release can still
be edited or deleted by someone with sufficient permissions. The embedded
script remains available in the proof-run comment after the 30-day Actions
artifacts expire.

Download the bundle with GitHub CLI, then validate and replay it:

```sh
gh run download RUN_ID --name acceptance-kit-red-proof --dir red-proof
acceptance-kit reproduce --artifact-dir red-proof
```

Replay one proof without rebuilding the other fixtures by adding its ID:

```sh
acceptance-kit reproduce --artifact-dir red-proof \\
  --proof PROOF_ID
```

The command validates the RED evidence, pinned revisions, environment
snapshot, and reproduction-script digest before execution. It replays the
suite and known-bad fixture at their recorded revisions, then compares the
new evidence with the original. Logs and replay evidence remain in the
reported workspace. Downloading is deliberately separate, so the gem does
not depend on GitHub CLI. Reproduction executes commands from the pinned
suite and fixture; only replay bundles from sources you trust.

The same bundle can be downloaded from its permanent Release tag without using
the Actions run or its retention window:

```sh
gh release download "acceptance-red-pr-$PR_NUMBER-$HEAD_SHA-$RUN_ID-$ATTEMPT" \
  --repo "$SUITE_REPOSITORY" --dir red-proof
tar -xzf red-proof/acceptance.red-proof-bundle.tar.gz -C red-proof
acceptance-kit reproduce --artifact-dir red-proof
```

The same artifact is available from the workflow run's **Artifacts** section
in the GitHub Actions UI.

### Local repository cache and reproduction state

Acceptance Kit keeps reusable Git objects separately from mutable worktrees:

- `$XDG_CACHE_HOME/acceptance-kit/repositories/suites/`: acceptance suites.
- `$XDG_CACHE_HOME/acceptance-kit/repositories/implementations/`: known-bad
  implementation repositories.
- `$XDG_CACHE_HOME/acceptance-kit/repositories/kit/`: Acceptance Kit itself.
- `$XDG_STATE_HOME/acceptance-kit/reproductions/`: retained suite and Kit
  worktrees and replay logs.
- `$XDG_STATE_HOME/acceptance-kit/fixture-worktrees/`: isolated implementation
  worktrees used to build known-bad fixtures.

When the XDG variables are unset, the cache defaults to
`~/.cache/acceptance-kit/` and state defaults to
`~/.local/state/acceptance-kit/`. Set `ACCEPTANCE_KIT_CACHE_HOME` or
`ACCEPTANCE_KIT_STATE_HOME` to override the corresponding application
directory. The cache is split by repository role, remote, and Git object
format. Repository fetch and worktree creation are serialized per cached
repository; independent worktrees remain isolated. Pinned revisions are retained by immutable local refs. New reproducer scripts
seed the caches from the validated source archive; legacy scripts still fetch
and verify the original PR-head ref.

Only Git objects are reused. Acceptance Kit does not reuse compiled fixture
binaries across runs. Remove obsolete cache repositories and retained state
only when no reproduction or proof run is using them. The script leaves its
working directory in place and prints its path. Archive-backed scripts replay
without a live PR-head ref; older scripts still check that ref against the
recorded SHA.

RED evidence pins the suite base and head revisions, each known-bad target,
the Acceptance Kit revision, and the observed test result. Failed proof
execution records diagnostics and never reports a verified RED result.

## Call the reusable RED workflow

Pin the reusable workflow once to a stable bootstrap commit. It reads the
implementation revision from the suite's `.acceptance-kit.yml`:

```yaml
name: Acceptance suite

on:
  pull_request:

permissions:
  contents: read

jobs:
  red:
    uses: ch1c0t/acceptance-kit/.github/workflows/red-proof.yml@<BOOTSTRAP_SHA>
    with:
      suite-repository: ${{ github.repository }}
      pull-request-number: ${{ github.event.pull_request.number }}
      base-sha: ${{ github.event.pull_request.base.sha }}
      head-sha: ${{ github.event.pull_request.head.sha }}
      git-object-format: sha256
```

Use `sha1` or `sha256` according to
`git rev-parse --show-object-format` in the suite repository. The workflow
checks out `refs/pull/<number>/head` from the base repository and verifies
the checked-out commit against `head-sha`. Its setup commands come from
`runner.setup` in the manifest, so the reusable workflow does not assume
a package manager.

## Publish the proof comment

The publisher wrapper runs on `workflow_run` and is pinned to the same
stable bootstrap commit. It reads its Kit revision from the suite default
branch, which makes the selection trusted. Supply `fallback-kit-ref` only
for the one-time migration when the default-branch manifest has no Kit pin:

```yaml
permissions:
  actions: read
  contents: write
  issues: write
  pull-requests: write

jobs:
  publish:
    uses: ch1c0t/acceptance-kit/.github/workflows/publish-red-proof.yml@<BOOTSTRAP_SHA>
    with:
      suite-repository: ${{ github.repository }}
      suite-default-branch: ${{ github.event.repository.default_branch }}
      git-object-format: sha256
      fallback-kit-ref: <BOOTSTRAP_SHA>
      pull-request-number: ${{ github.event.workflow_run.pull_requests[0].number }}
      head-sha: ${{ github.event.workflow_run.head_sha }}
      run-id: ${{ github.event.workflow_run.id }}
```

The publisher downloads evidence from the originating workflow run,
validates the versioned JSON contract, checks that evidence names the same
suite head and run, and queries GitHub again to ensure the PR still points at
that head. Stale runs and missing evidence are skipped. It resolves artifact IDs from the originating run and adds clickable links
to the standalone Ruby reproducer and complete evidence bundle. Missing or
expired artifacts are omitted. It updates only the summary comment identified by
`<!-- acceptance-kit-red-proof -->`. Each proof run attempt gets a separate
append-only comment identified by suite head SHA, workflow run ID, and
attempt. The complete standalone Ruby script is HTML-escaped and embedded in
that immutable record; the summary links to it and its Release. The report is
HTML-escaped and truncated before being embedded.

The publisher job needs `actions: read`, `contents: write`,
`issues: write`, and `pull-requests: write`. The caller's
`workflow_run` workflow must grant those permissions too; a reusable
workflow cannot elevate its caller's token permissions. Enable immutable
releases in the suite repository to prevent published release tags and assets
from being replaced or deleted. Never select publisher implementation from
the PR head or its artifacts.

## GREEN evidence

GREEN independently pins implementation, suite, and workflow revisions.
The `change` record is provider-neutral: it requires a repository and
revision and may include a human-readable ID and absolute URL. It does not
assume GitHub pull-request numbering.

The JSON Schemas use Draft 2020-12. Ruby validators enforce additional
cross-field invariants. Project-specific test cases and subject adapters
remain in each project's acceptance repository; this kit owns reusable proof
mechanics, evidence contracts, and trusted RED publication.
