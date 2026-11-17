# Contributing
Read [AGENTS](../AGENTS.md) and the relevant [module](modules/README.md), [testing](TESTING.md) and [audit](AUDIT.md) first. Obtain explicit task approval and outline the plan. Claim the task in the owner's agreed tracker before editing; do not create unsolicited issues/comments. Use one branch per task, small PRs and one concern per PR. Do not refactor shared modules as a side effect.

Coordinate ownership of shared files; recheck the base before pushing. Preserve other work, avoid force pushes and resolve overlap explicitly. Keep tool-specific rule files as short pointers to AGENTS.md; none existed at the reviewed base.

Every behavior-changing PR updates affected docs and README; significant decisions add an ADR. PR descriptions state problem/result, docs read/updated, validation and remaining limitations. Auth/identity, money, storage/migration, encryption, server authority and content-rights changes need extra owner review.

CI/CD and release operations require permission. Opening a PR can trigger workflows: inspect .github/workflows first. Use [skip ci] for an authorized docs-only no-pipeline task; do not change workflow definitions to bypass checks. Pending skipped checks may block merging and must not be silently removed.

For app updates the owner's default is tested GitHub main integration plus matching compiled/Xcode ZIPs, README and coordinated version/build updates. Explicit task limits override that default: this documentation setup is PR-only, no merge, build, deployment or release. Do not upload builds, publish website/R2 content, submit to Apple or incur fees outside authorized scope.
