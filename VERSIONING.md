# Versioning policy

Aether uses a simple owner-defined development sequence.

- `0.3` — Core Complete baseline
- `0.31` — first approved update after `0.3`
- `0.32`, `0.33`, and so on — subsequent approved publishes
- `1.0` — first production-ready, signed, and notarized release

The version is treated as a sequence label rather than conventional semantic versioning. After `0.39`, continue with `0.40`; do not shorten it to `0.4`, because `0.4` would be interpreted as an earlier sequence value by standard version comparison.

The root `VERSION` file is the single source of truth for the marketing version. GitHub Actions uses its unique workflow run number as `CFBundleVersion`, so every compiled artifact has a monotonically increasing build identifier.

Release tags mirror the product version, such as `v0.3`, `v0.31`, and `v1.0`. Tags are created only after a successful build and approval.

Every approved feature batch must:

1. Update `VERSION` when the product version changes.
2. Update `CHANGELOG.md` before the consolidated commit.
3. Produce an artifact named with version, build, and architecture.
4. Display both marketing version and build number in Aether Settings.

## Build authorization

Normal repository pushes do not compile the app. After the owner approves a publish, the consolidated release commit includes `[release-build]` in its message. That marker authorizes exactly one GitHub Actions artifact build for that publish. Manual workflow dispatch remains available for an explicitly approved rerun.
