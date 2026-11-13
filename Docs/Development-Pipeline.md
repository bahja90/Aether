# Aether Engine development pipeline

## Version 0.50 (42) — implemented, awaiting native release verification

- [x] Per-display wallpaper and crop persistence: existing renderer retained; use persistent hardware display UUIDs, migrate older connected-display assignments and automation selections, and preserve disconnected assignments for reconnection.
- [x] Automatic rotation: playlists can follow current favorites, target a display, and supply separate day/night collections. Only downloaded media rotates; shuffle avoids immediate repeats when alternatives exist.
- [x] Offline reliability: retain encrypted downloaded assets and the last valid cached catalog across launch. No online request is required to restore a downloaded wallpaper. Existing protected-cache behavior retained.
- [x] New Arrivals: catalog entries ordered by when this Mac first discovered them; persistent New badges clear when details are opened. First-discovery dates are not represented as publisher release dates.
- [x] Accessibility: keep system Reduce Motion behavior for desktop playback and previews; disable download transitions with Reduce Motion, add keyboard activation to gallery cards, and label playback and automation controls.
- [x] Report a wallpaper problem: review/copy a report or open an email draft containing wallpaper ID, title, category, issue and app version. No automatic send, file attachment, local path or diagnostic upload.
- [x] Safe catalog updates: bounded decode and complete validation before atomic cache replacement; reject duplicate IDs, unsupported manifests and IDs colliding with local imports. Failed updates retain the working library.
- [x] First-launch setup: skippable onboarding explains choosing/downloading/applying the first wallpaper and the optional support purchase.
- [x] Purchase clarity: footer shows “One-time purchase · No subscription”, a visible Restore Purchases control, and supporter status after purchase.
- [x] Tags for all 49 currently published wallpapers: 1–5 relevant publisher tags each, Aether author. Catalog metadata is read-only even after download; only local imports can edit tags/category/title. New publishing preparation requires valid tags.

## Release verification still required

- [ ] Run macOS compilation and automated tests on GitHub Actions or Xcode.
- [ ] Test the UI with keyboard and VoiceOver, Reduce Motion, window resizing, multiple displays, unplug/reconnect and sleep/wake on a physical Mac.
- [ ] Verify encrypted downloaded video and still-image playback after a fully offline restart, plus a failed catalog refresh.
- [ ] Test StoreKit purchase, cancellation, restore and refund in TestFlight; confirm the product and price in App Store Connect.
- [ ] Archive, sign and upload 0.50 (42) using Xcode. No Xcode Cloud workflow is configured as of this update.

## Content publishing

`Content/catalog.json` and `Sources/Aether/Resources/catalog.json` contain the same tagged 49-entry snapshot. Media URLs, SHA-256 values, sizes and pixel dimensions are unchanged from the live R2 manifest.

The current R2 manifest has no tags. Version 0.50 supplies bundled publisher tags for matching stable IDs **and matching asset hashes**, so refreshing the existing manifest does not remove them. Explicit tags in a future remote manifest take priority. The R2 object itself has not been changed by this GitHub update. Publish the prepared catalog through the normal catalog workflow when ready.

## Separate pre-release work

Authorized private asset delivery remains pending: encrypted local caching is not DRM, and public R2 URLs still expose original assets. Do not promise copying is impossible.

Lightweight video previews, seamless-loop processing and the later unapproved suggestion list are outside this update. Frame interpolation remains deferred.
