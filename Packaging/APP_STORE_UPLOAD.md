# Aether Engine — App Store upload

Open **AetherEngine.xcodeproj**, not Package.swift, to archive the macOS app.

1. Pull the latest main branch on your Mac. Each new app update must advance its product version and build together using `python3 Packaging/release-version.py --next` before committing the release; do not bump again when merely pulling an already-prepared release.
2. Open AetherEngine.xcodeproj in Xcode.
3. In Xcode > Settings > Accounts, sign in with the Apple account that has access to the App Store Connect app.
4. Select the AetherEngine target > Signing & Capabilities. Choose the developer team that owns App Store Connect app 6832689357; keep automatic signing enabled.
5. Confirm Bundle Identifier com.bahja90.aether, Version matching VERSION (currently 0.45), and Build 37 or a higher unique build number.
6. Select the AetherEngine scheme and My Mac. Run and verify image/video imports, wallpaper application, downloads and optional microphone effects under App Sandbox.
7. Product > Archive. In Organizer, Distribute App > App Store Connect > Upload (or the equivalent App Store Connect distribution flow in your Xcode version).
8. Allow Apple to process the build. Update the draft version to match VERSION (currently 0.45), then select the new 0.45 build in App Store Connect.

Use Apple Distribution signing for the Mac App Store. The separate Developer ID notarization script and downloadable ad-hoc test ZIP are for other distribution workflows.

The Validate App Store Archive GitHub workflow checks compilation and archive structure without signing. Its unsigned archive is a validation artifact, not a signed App Store submission.

If an upload reports a duplicate build, increase CURRENT_PROJECT_VERSION in the target before archiving again. Do not change the Bundle ID.

The App Store target enables App Sandbox, user-selected file read/write access for import/export panels, outgoing HTTPS connections for packs/update checks, and optional microphone input. Signed physical-Mac testing and Apple's upload validation remain required.

For the free-app purchase model, product setup and test checklist, see [MONETIZATION_AND_TESTFLIGHT.md](MONETIZATION_AND_TESTFLIGHT.md).

