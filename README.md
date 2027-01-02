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
gem install ./acceptance-kit-0.2.4.gem
acceptance-kit validate-manifest .acceptance-kit.yml
```

The gem has no runtime gem dependencies. Its executable is installed as
`acceptance-kit`; the checkout's `bin/acceptance-kit` remains available
for development. Use `acceptance-kit --help` (or `-h`) to list commands and
`acceptance-kit --version` (or `-v`) to print the installed gem version.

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
For a pull-request run with an immutable Kit revision, the runner creates
`build/acceptance.red-reproduce.rb`: a compact Ruby launcher containing a
versioned JSON descriptor after its `__END__` marker. The replay engine and
repository-cache implementation live in the installed gem rather than being
copied into every script. The launcher checks the replay protocol, and the
installed gem checks its minimum version and exact Ruby requirement before
fetching the pinned suite and Kit commits. It then invokes `prove` from the
pinned Kit checkout; the installed gem is only the bootstrap, not the
implementation being tested. Git and fetchable source commits are still
required. Bundles created before this change with a self-contained Ruby or
shell reproducer remain supported.

Install a compatible gem before running an archived script or replaying a
bundle:

```sh
gem install acceptance-kit -v ">= 0.2.4"
```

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
- `build/acceptance.red-reproduction.json`: revision pins and a SHA-256
  digest for the reproduction script.
- `build/acceptance-proof-work/environment.txt`: Ruby, Git, and toolchain
  version snapshot. It deliberately excludes arbitrary process environment
  variables.
- `build/acceptance-proof-work/logs/`: complete fixture, setup, and test
  command output.
- `progress.jsonl` in each replay workspace: timestamped stage events and
  redacted command metadata.
- `build/acceptance-proof-work/reports/`: raw RSpec JSON reports.
- `build/acceptance-proof-work/diagnostics.json`: index of the diagnostic
  files produced for each proof.

The reusable RED workflow uploads the complete evidence bundle as a ZIP
artifact for 30 days. It also uploads `acceptance.red-reproduce.rb` as a
separate, unarchived artifact for the same retention period. The trusted RED
proof comment links directly to the Ruby reproducer and to the complete bundle.
Both links require a GitHub login and stop working when their artifacts expire.

Download the bundle with GitHub CLI, then validate and replay it:

```sh
gh run download RUN_ID --name acceptance-kit-red-proof --dir red-proof
acceptance-kit reproduce --artifact-dir red-proof
```

A permanent per-head comment includes two ways to select itself.
The append-only record uses the pull-request URL and its immutable suite
head SHA because a comment cannot know its own GitHub comment ID before
publication:

```sh
# Find and validate the record without executing it.
acceptance-kit reproduce \
  --record https://github.com/OWNER/REPO/pull/NUMBER \
  --head SUITE_HEAD_SHA

# Execute the independently pinned RED proof.
acceptance-kit reproduce \
  --record https://github.com/OWNER/REPO/pull/NUMBER \
  --head SUITE_HEAD_SHA --yes
```

The mutable summary comment can use the exact permanent-record permalink:

```sh
acceptance-kit reproduce \
  --record https://github.com/OWNER/REPO/pull/NUMBER#issuecomment-COMMENT_ID
```

Record mode verifies the GitHub Actions author, unchanged comment timestamps,
comment and pull-request identity, per-head marker, launcher SHA-256,
canonical launcher template, descriptor, source URLs, and runtime pins.
The `--head` selector searches the PR's comment pages for exactly one
GitHub Actions record with the requested immutable suite head. It rejects
missing or duplicate matches. It does not run setup or build commands unless
execution is explicitly authorized with `--yes`:

```sh
acceptance-kit reproduce \
  --record https://github.com/OWNER/REPO/pull/NUMBER#issuecomment-COMMENT_ID \
  --yes
```

During replay, stage updates and command output are streamed as they happen.
The runner reports the pinned Ruby, Git, Kit, suite, and workspace; repository
cache hits and misses; checkout and worktree creation; fixture preparation
and builds; each test command's working directory, redacted argv, exit status,
and duration; and the final proof classification. It does not invent
percentage estimates for work that cannot be measured.

The replay workspace retains two complementary logs:

- `reproduction.log`: combined output from the pinned proof process,
  including streamed setup, fixture-build, and test output.
- `progress.jsonl`: timestamped stage and command events, suitable for
  programmatic inspection. It records credential-redacted argv and is created
  with owner-only permissions.

The final status distinguishes `RED VERIFIED` (every selected proof matched
its expected known-bad behavior), `RED NOT REPRODUCED` (the tests ran but
their observed results differed), `INFRASTRUCTURE ERROR` (setup, checkout,
build, or report generation stopped verification), and `NO RED PROOF
EXECUTED` (no proof evidence was produced). A successful child-process exit
without proof evidence is not reported as a verified RED result. Ordinary
`acceptance-kit prove` runs remain quiet unless the progress-log environment
setting is explicitly provided.

Use `--proof PROOF_ID` to replay only one registered proof. The record
contains no original evidence JSON, so this independently verifies the
pinned RED behavior but cannot compare the replay with the original evidence.
Use the complete evidence bundle when that comparison is required.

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
repository; independent worktrees remain isolated. Pinned revisions are
retained by immutable local refs, and exact SHA pins are checked before the pinned Kit is invoked.

Only Git objects are reused. Acceptance Kit does not reuse compiled fixture
binaries across runs. Remove obsolete cache repositories and retained state
only when no reproduction or proof run is using them. The script leaves its working directory in place and prints its path.
A commit must still be available from the source repository or an existing
local cache; a SHA pin prevents substitution but does not archive Git objects.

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
to the compact Ruby reproducer and complete evidence bundle. Missing or
expired artifacts are omitted. It updates one mutable summary comment identified by
`<!-- acceptance-kit-red-proof -->`. When the evidence bundle contains a
Ruby reproducer and matching metadata, it also creates a separate,
append-only comment identified by the exact suite head SHA. That record embeds
the complete script as escaped text, records its SHA-256, and is never
rewritten by later proof runs. The publisher verifies the script digest and
metadata against the evidence before publishing it. Scripts too large for a
GitHub comment are omitted from the permanent record; artifact links remain
available while their artifacts are retained. The report is HTML-escaped and
truncated before being embedded.

The publisher job needs `actions: read`, `contents: read`,
`issues: write`, and `pull-requests: write`. The caller's
`workflow_run` workflow must grant those permissions. Never select the
publisher implementation from the PR head or its artifacts.

## GREEN evidence

GREEN independently pins implementation, suite, and workflow revisions.
The `change` record is provider-neutral: it requires a repository and
revision and may include a human-readable ID and absolute URL. It does not
assume GitHub pull-request numbering.

The JSON Schemas use Draft 2020-12. Ruby validators enforce additional
cross-field invariants. Project-specific test cases and subject adapters
remain in each project's acceptance repository; this kit owns reusable proof
mechanics, evidence contracts, and trusted RED publication.
