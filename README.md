# Acceptance Kit

Acceptance Kit defines reusable contracts and tools for black-box
acceptance testing across projects and implementation languages.

This first slice establishes versioned proof manifests and machine-readable
RED/GREEN evidence. It does not yet contain a runner, project harness,
GitHub publisher, or package-manager-specific installer.

## Validate the examples

\`\`\`sh
bin/acceptance-kit validate-manifest examples/proof-manifest.yml
bin/acceptance-kit validate-evidence examples/red-evidence.json
bin/acceptance-kit validate-evidence examples/green-evidence.json
\`\`\`

## Contracts

- \`schemas/proof-manifest.v1.schema.json\`: RED proof inputs.
- \`schemas/red-evidence.v1.schema.json\`: known-bad test evidence.
- \`schemas/green-evidence.v1.schema.json\`: implementation test evidence.

All source references use immutable 40- or 64-character Git object IDs.
GREEN independently pins the implementation, suite, and workflow revisions.
A RED proof or an implementation PR association is not GREEN evidence.

The manifest identifies the project and suite, configures changed-test
selection, and registers each behavior against a known-bad source revision.
Build and preparation commands are arrays of arguments; the kit assumes no
particular package manager or build system.

The JSON Schemas use Draft 2020-12 and are the language-neutral contract.
The Ruby validator is a dependency-free convenience implementation. It
also enforces cross-field invariants, such as matching a verified proof's
observed counts and failure messages to its expected result.

Project-specific tests and subject adapters remain in each project's
acceptance repository. The kit will own generic proof execution, report
adapters, evidence validation, and reusable CI/publication mechanics. This
first PR establishes the stable inputs and outputs before extracting
executor-specific runner code.
