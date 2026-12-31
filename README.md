# Acceptance Kit

Acceptance Kit provides reusable contracts, proof execution, and evidence
publication for black-box acceptance testing across projects and languages.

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
`build/acceptance.red-reproduce.sh`. It clones the exact Kit and suite
revisions, checks that the pull-request head has not moved, and reruns the
registered proof. The script requires Git and the exact Ruby version recorded
in the original environment snapshot.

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
independently of the suite's format.

The runner writes:

- `build/acceptance.red-evidence.json`: authoritative machine-readable
  proof results.
- `build/acceptance.red-report.md`: reviewer-oriented proof report and
  reproduction instructions.
- `build/acceptance.red-reproduce.sh`: executable reproduction entrypoint
  for pull-request proofs with a pinned Kit revision.
- `build/acceptance-proof-work/environment.txt`: Ruby, Git, and toolchain
  version snapshot. It deliberately excludes arbitrary process environment
  variables.
- `build/acceptance-proof-work/logs/`: complete fixture, setup, and test
  command output.
- `build/acceptance-proof-work/reports/`: raw RSpec JSON reports.
- `build/acceptance-proof-work/diagnostics.json`: index of the diagnostic
  files produced for each proof.

The reusable RED workflow uploads these files as one artifact for 30 days.
Download it with GitHub CLI and run the bundled script:

```sh
gh run download RUN_ID --name acceptance-kit-red-proof --dir red-proof
(cd red-proof && bash ./acceptance.red-reproduce.sh)
```

The same artifact is available from the workflow run's **Artifacts** section
in the GitHub Actions UI. The script leaves its working directory in place
and prints its path. It stops rather than testing a different PR head if the
PR head no longer matches the recorded revision.

RED evidence pins the suite base and head revisions, each known-bad target,
the Acceptance Kit revision, and the observed test result. Failed proof
execution records diagnostics and never reports a verified RED result.

## Reusable RED workflows

Pin the workflow reference and its `kit-ref` input to the same immutable
Acceptance Kit commit. The first workflow runs without write permissions and
stores evidence, a reproduction script, and diagnostic logs as artifacts.

A consumer's pull-request workflow can call it like this:

```yaml
name: Acceptance suite

on:
  pull_request:

permissions:
  contents: read

jobs:
  red:
    uses: ch1c0t/acceptance-kit/.github/workflows/red-proof.yml@<KIT_SHA>
    with:
      kit-ref: <KIT_SHA>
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
`runner.setup` in the manifest, so the reusable workflow does not assume a
package manager. The default Ruby version is pinned to `4.1.0`; consumers may
override `ruby-version` and the generated script records and checks the
actual version used.

### Publish the proof comment

The publisher is intentionally separate. A consumer keeps this wrapper
workflow on its default branch and triggers it after the pull-request workflow
completes. The wrapper is the trust boundary: it pins the publisher code and
grants the write permissions that the RED job does not receive.

```yaml
name: Publish acceptance proof

on:
  workflow_run:
    workflows: ["Acceptance suite"]
    types: [completed]

permissions:
  actions: read
  contents: read
  issues: write
  pull-requests: write

jobs:
  publish:
    if: >-
      github.event.workflow_run.event == 'pull_request' &&
      github.event.workflow_run.pull_requests[0].number != ''
    uses: ch1c0t/acceptance-kit/.github/workflows/publish-red-proof.yml@<KIT_SHA>
    with:
      kit-ref: <KIT_SHA>
      suite-repository: ${{ github.repository }}
      pull-request-number: ${{ github.event.workflow_run.pull_requests[0].number }}
      head-sha: ${{ github.event.workflow_run.head_sha }}
      run-id: ${{ github.event.workflow_run.id }}
```

The publisher downloads evidence from the originating workflow run,
validates the versioned JSON contract, checks that evidence names the same
suite head and run, and queries GitHub again to ensure the PR still points at
that head. Stale runs and missing evidence are skipped. It updates one comment
identified by `<!-- acceptance-kit-red-proof -->` rather than appending a
comment on every run. The report is HTML-escaped and truncated before being
embedded.

The publisher job needs `actions: read`, `contents: read`,
`issues: write`, and `pull-requests: write`. The caller's
`workflow_run` workflow must grant those permissions. Keep that wrapper on
the default branch and pin `kit-ref` to a reviewed commit; do not derive it
from PR code.

## GREEN evidence

GREEN independently pins implementation, suite, and workflow revisions.
The `change` record is provider-neutral: it requires a repository and
revision and may include a human-readable ID and absolute URL. It does not
assume GitHub pull-request numbering.

The JSON Schemas use Draft 2020-12. Ruby validators enforce additional
cross-field invariants. Project-specific test cases and subject adapters
remain in each project's acceptance repository; this kit owns reusable proof
mechanics, evidence contracts, and trusted RED publication.
