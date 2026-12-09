# Versioning policy

Every user-facing app update advances the product version: 0.43 → 0.44 → 0.45.
The build number also increases because Apple requires it to identify uploaded binaries.
A retry of the same release may increase only its build; a new feature/fix update must advance the product version too.

Before each release batch, run:

```sh
python3 Packaging/release-version.py --next
python3 Packaging/release-version.py --check
```

The release command advances VERSION, both Xcode marketing versions, both Xcode build numbers and the packaged Info.plist together. Never use floating-point arithmetic for version labels: after 0.49 comes 0.50. VERSION is the marketing-version source of truth. CI rejects inconsistent release metadata. SwiftPM CI artifacts retain a unique workflow-run build identifier; Xcode archives use CURRENT_PROJECT_VERSION.

Update CHANGELOG.md and the App Store Connect version field to the same product version before selecting the new uploaded build. Existing uploaded binaries cannot be relabeled. TestFlight groups need the new version/build assigned or automatic distribution enabled.

Release tags mirror the product version and are created only after successful validation. Each approved release commit includes [release-build] to authorize one macOS artifact workflow. Normal source-only pushes do not compile the app; manual dispatch can rerun validation.

Release candidates (see [Docs/RELEASE_PROCESS.md](Docs/RELEASE_PROCESS.md)): every candidate handed over for testing is a new version and build, e.g. 0.65.0 (80), then 0.65.1 (81) after one fix round. Nothing is handed over between candidates. The `[release-build]` marker belongs to `macos-build.yml`, which the release process proposes to remove.
