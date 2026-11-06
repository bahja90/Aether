# Aether release checklist

## Product gate

- All P0 acceptance tests pass on Apple Silicon.
- Wallpaper placement is verified across Spaces, Mission Control, Stage Manager, and multiple displays.
- Battery, Low Power Mode, full-screen pausing, playlists, schedules, and restoration are verified.
- VoiceOver, keyboard navigation, Reduce Motion, and window resizing are verified.
- The changelog and `VERSION` agree.

## Build gate

- Model tests pass.
- The release binary contains only `arm64`.
- The app bundle contains `PrivacyInfo.xcprivacy`.
- The app bundle contains exactly five labeled concept-preview images.
- Wallpaper Studio inspection, loop persistence, poster export, and Apply controls pass on Apple Silicon.
- The artifact version and build number match the app’s About settings.
- The final artifact digest is recorded.

## Distribution gate

- Sign with a Developer ID Application certificate and hardened runtime.
- Notarize with Apple and staple the ticket.
- Validate with `spctl --assess --type execute` on a clean Mac.
- Host the signed update archive and update manifest over HTTPS.
- Set `AetherUpdateFeedURL` in the production Info.plist to the HTTPS manifest.
- Tag the verified commit using the approved product version.

The current GitHub workflow uses ad-hoc signing for private testing. Production Developer ID signing and notarization require the owner’s Apple Developer credentials and are intentionally not stored in the repository.
