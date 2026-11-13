# Aether Engine development pipeline

## Approved additions — 13 November 2026

Status: planned; implementation and verification remain pending. Audit existing behavior first and extend it where necessary. These additions do not replace outstanding release validation, purchase testing or asset-delivery protection work.

- [ ] **Per-display wallpapers:** Independently select and persist each monitor’s wallpaper and crop position; verify reconnect and sleep/wake behavior.
- [ ] **Automatic rotation:** Rotate favorites on a configurable schedule, with optional separate daytime and nighttime collections.
- [ ] **Offline reliability:** Keep downloaded wallpapers usable without internet access, including after restarting the app; handle unavailable online content clearly.
- [ ] **New-content section:** Show recently published wallpapers and persist which items the user has viewed.
- [ ] **Accessibility controls:** Respect Reduce Motion; verify readable controls, keyboard navigation and VoiceOver labels.
- [ ] **Report a wallpaper problem:** Provide reporting for playback failures, broken downloads and incorrect categories, including the wallpaper ID. Let users review reports before sending.
- [ ] **Safe catalog updates:** Validate a replacement catalog before adoption; retain the last working catalog when a fetch fails or the replacement is invalid.
- [ ] **First-launch setup:** Offer a simple, skippable path to selecting the first wallpaper and explain the optional Support This Art one-time purchase.

Scope: suggestions 3–10 were approved. Lightweight video previews and seamless-loop work were not added in this selection.

- [ ] **Purchase clarity:** Show “One-time purchase · No subscription” beside the Support This Art button and keep Restore Purchases easy to find. Audit the existing settings copy and extend the footer purchase presentation as needed.
