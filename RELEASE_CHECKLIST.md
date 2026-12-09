# Aether release checklist

> Historical gates from the 0.51 era, kept for reference. Releases now follow [Docs/RELEASE_PROCESS.md](Docs/RELEASE_PROCESS.md) and the [ship checklist](Docs/SHIP_CHECKLIST.md).

## Final-release branding gate

- Owner decision (2026-11-14): replace the current logo with **Aether Monogram** before the full public release. The selected design is the middle icon in the three-way comparison, originally concept 5 in the five-concept board; it is not Glass Ribbon.
- Approved visual reference: https://chatgpt.com/library?file_id=libfile_c134554093948191ab3c47b3fcb29556&account_id=personal . Original concept board: https://chatgpt.com/library?file_id=libfile_5d7833f817f081918879db8a2a79de5a&account_id=personal .
- Prepare production icon masters and small-size variants; apply consistently to the macOS app icon, in-app branding, watermark, App Store assets and support pages.
- Future documents, websites and videos must use the same Aether Monogram identity, coordinated colors, typography and visual treatment. Produce a concise brand guide and reusable templates before creating release collateral.
- Visually verify small icons, monochrome uses, light/dark backgrounds and watermark legibility before approving the full release. This checklist records the decision; it does not claim the new assets are implemented.

## 0.51 integration gates

- Monogram PNG source now matches the approved website asset. Final small-icon, watermark and collateral review remains pending.
- Extended video decoder is not yet bundled; do not promise universal playback.
- Community backend requires D1, Cloudflare Access and production validation.
- App Store privacy answers must be updated for new community/optional analytics data.
- See `Docs/Release-0.51.md` for outstanding acceptance and submission work.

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

## Deferred owner decisions

- [ ] **Content Rights declaration (App Store Connect › App Information).** Currently "does not contain, show, or access third-party content". Owner decision 2 Dec 2026: revisit once the app is mature, tested and feature-complete, and before third-party publisher packs leave preview. See RELEASE_STATUS.md › App Store Connect status.
