# Contributing and parallel work

Read [AGENTS.md](../AGENTS.md) first. Claim a task in an existing issue or agreed task record before starting; agree on affected files and scope. If several developers or agents are already active, check their claims and branches. This policy does not authorize spawning agents or sending messages.

1. Propose a plan and obtain owner approval for implementation; a specific owner task can provide that approval.
2. Create a branch per task from `develop` (see [release process](RELEASE_PROCESS.md)); pull requests go into `develop`, and only releases go into `main`. Use small PRs with one concern. Do not refactor shared modules as a side effect.
3. Coordinate ownership before overlapping edits. Preserve concurrent work and resolve conflicts by reading both changes; do not replace another developer's branch.
4. Update module docs with behavior changes in the same PR, and add an [ADR](decisions/README.md) for significant decisions. Agent-specific files contain only a pointer to root AGENTS.md.
5. Review auth/identity, purchases, persistence/migrations, deletion, encryption, remote-content validation and server authority with extra care and explicit reviewer attention. Cross-repository API changes need coordinated contract verification.
6. Validate the applicable [test scenarios](TESTING.md) and run `bash Packaging/preflight.sh` on the Mac; a PR is mergeable when it meets the [definition of done](RELEASE_PROCESS.md#definition-of-done). PR descriptions name docs read, docs updated, validation evidence, gaps and owner decisions needed.
7. Inspect workflow triggers before pushing/opening a PR. CI, deployment, release, R2 publication, Apple submission and merging need owner authorization. A docs-only task with no CI permission uses a `[skip ci]` head commit; don't remove the marker or edit workflows as a workaround. Draft status alone doesn't prevent PR workflows.

PR body: the repository's [pull request template](../.github/pull_request_template.md). Previously suggested PR body:

- Problem and resulting behavior (or documentation scope).
- Docs read / docs updated.
- Validation performed and platform limitations.
- Risks, discrepancies, uncovered scenarios and approvals still needed.

Historical release instructions describe mechanics, not current permission. AGENTS.md is the single source of agent rules. Never include real user fixtures, secrets or signing material in a PR.

GitHub documents the commit-marker behavior in [Skipping workflow runs](https://docs.github.com/en/actions/how-tos/manage-workflow-runs/skip-workflow-runs). Skipped required checks can remain pending; the owner can separately authorize validation before merge.
