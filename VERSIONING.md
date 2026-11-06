# Versioning policy

Aether uses semantic versioning: `MAJOR.MINOR.PATCH`.

- `0.x.y` — product development and private beta
- `MINOR` — an approved feature batch or milestone
- `PATCH` — compatible fixes and polish within a milestone
- `1.0.0` — first production-ready, signed, and notarized release

The root `VERSION` file is the single source of truth for the marketing version. GitHub Actions uses its unique workflow run number as `CFBundleVersion`, so every compiled artifact has a monotonically increasing build identifier.

Release candidates use Git tags such as `v0.2.0-alpha.1` or `v1.0.0-rc.1`. Tags are created only after a successful build and approval. Stable releases use tags such as `v1.0.0`.

Every approved feature batch must:

1. Update `VERSION` when the semantic version changes.
2. Update `CHANGELOG.md` before the consolidated commit.
3. Produce an artifact named with version, build, and architecture.
4. Display both marketing version and build number in Aether Settings.

## Build authorization

Normal repository pushes do not compile the app. After the owner approves a publish, the consolidated release commit includes `[release-build]` in its message. That marker authorizes exactly one GitHub Actions artifact build for that publish. Manual workflow dispatch remains available for an explicitly approved rerun.
