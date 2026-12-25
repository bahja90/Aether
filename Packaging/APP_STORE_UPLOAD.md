# Aether Engine — App Store upload

The first upload from the owner's new developer account: follow [Docs/NEW_ACCOUNT.md](../Docs/NEW_ACCOUNT.md) before this page.

Open **AetherEngine.xcodeproj**, not Package.swift, to archive the macOS app.

1. Pull the latest main branch on your Mac. Each new app update must advance its product version and build together using `python3 Packaging/release-version.py --next` before committing the release; do not bump again when merely pulling an already-prepared release.
2. Open AetherEngine.xcodeproj in Xcode.
3. In Xcode > Settings > Accounts, sign in with the Apple account that has access to the App Store Connect app.
4. Select the AetherEngine target > Signing & Capabilities. Check that both targets name the team that owns the app (set with `Packaging/app-identity.py`, not by hand); keep automatic signing enabled.
5. Confirm Bundle Identifier com.bahja90.aether, Version matching `VERSION` and Build matching `CURRENT_PROJECT_VERSION`.
6. Select the AetherEngine scheme and My Mac. Run and verify image/video imports, wallpaper application, downloads and optional sound effects (microphone and the Mac's sound) under App Sandbox.
7. Product > Archive. In Organizer, Distribute App > App Store Connect > Upload (or the equivalent App Store Connect distribution flow in your Xcode version).
8. Allow Apple to process the build. Create or update the App Store version to match `VERSION`, then select the matching build in App Store Connect. Only one macOS version can be in review: a version that is Waiting for Review must be removed from review before a new build can be submitted.

Use Apple Distribution signing for the Mac App Store. The separate Developer ID notarization script and downloadable ad-hoc test ZIP are for other distribution workflows.

The Validate App Store Archive GitHub workflow checks compilation and archive structure without signing. Its unsigned archive is a validation artifact, not a signed App Store submission.

If an upload reports a duplicate build, increase CURRENT_PROJECT_VERSION in the target before archiving again. Do not change the bundle ID of an app that has been uploaded.

The App Store target enables App Sandbox, user-selected file read/write access for import/export panels, outgoing HTTPS connections for the catalog and downloads, and optional sound input for effects (the microphone or, since 0.67, the sound the Mac plays). Signed physical-Mac testing and Apple's upload validation remain required.

The Support This Art in-app purchase must be added to the same review submission as the app version (In-App Purchases › product › Add for Review) until it has been approved once. See [App Store Connect status](../RELEASE_STATUS.md#app-store-connect-status).

For the free-app purchase model, product setup and test checklist, see [MONETIZATION_AND_TESTFLIGHT.md](MONETIZATION_AND_TESTFLIGHT.md).
