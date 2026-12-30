# Acceptance Kit

Acceptance Kit provides reusable contracts and tools for black-box
acceptance testing across projects and implementation languages.

## Validate contracts

~~~sh
bin/acceptance-kit validate-manifest .acceptance-kit.yml
bin/acceptance-kit validate-evidence build/acceptance.red-evidence.json
~~~

## Run RED proofs

Check out the exact suite head and provide its base and head commit IDs:

~~~sh
bin/acceptance-kit prove \
  --root . \
  --manifest .acceptance-kit.yml \
  --base "$BASE_SHA" \
  --head "$HEAD_SHA"
~~~

The current checkout must equal \`--head\`. The runner compares base to head,
selects proofs for changed acceptance tests, and runs all proofs when a
configured shared-support or manifest path changes. A changed test without
a registered proof fails. Unrelated changes produce a successful no-op and
remove any stale evidence file.

The proof manifest contains a \`runner\` block. Its command is an argv array,
not a shell string. The special argument \`{tests}\` expands to selected test
paths as separate arguments. \`{report}\` expands to the per-proof JSON
report path; \`{artifact}\` expands to the built known-bad executable.
Environment values support \`{artifact}\` and \`{report}\` substitutions.

The first report adapter is \`rspec-json-v1\`. It checks the process exit
status, RSpec example and failure counts, and every expected diagnostic
fragment. Other test frameworks can be added as report adapters without
changing fixture preparation or changed-test selection.

Known-bad fixture targets use immutable commit IDs. Optional \`clone_url\`
allows non-GitHub Git servers; when omitted, the runner uses the public
GitHub clone URL for the declared \`owner/repository\`. Preparation and
build commands are argv arrays executed in the fixture checkout. They can
invoke the project's own dependency setup, so the kit does not assume APT,
APK, or a particular build system. Fixture binaries are cached by target
within one runner invocation.

The runner writes:
- \`build/acceptance.red-evidence.json\`: machine-readable proof results.
- \`build/acceptance.red-report.md\`: a reviewer-oriented summary.

RED evidence pins the suite base and head revisions, each known-bad target,
and
the observed test result. A failed proof records its diagnostic and never
reports a verified RED result.

## GREEN evidence

GREEN independently pins implementation, suite, and workflow revisions.
The \`change\` record is provider-neutral: it requires a repository and
revision and may include a human-readable \`id\` and absolute \`url\`. It does
not assume GitHub pull-request numbering.

The JSON Schemas use Draft 2020-12. Ruby validators enforce additional
cross-field invariants. Project-specific test cases and subject adapters
remain in each project's acceptance repository; this kit owns reusable
proof mechanics and evidence contracts.
