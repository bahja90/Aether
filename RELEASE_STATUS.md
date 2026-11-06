# Aether 0.40 responsiveness candidate

## New evidence and mitigation

The supplied 0.39 process sample captures all 1,186 main-thread samples within run-loop SwiftUI view/app graph and menu/status-host work. The footprint is 2.3 GB. It supports UI update livelock rather than waiting for a decoder, but cannot prove a single application setter or Apple framework defect.

0.40 removes MenuBarExtra, keeps an AppKit status item, limits model observation to views/commands and applies guarded window appearance directly. The native menu is built only when opened. Startup tests now require repeated main-run-loop heartbeats instead of merely process survival.

Swift compilation, native menu interaction, memory behavior and responsiveness on macOS 27.2 remain pending. The CI environment is macOS 15. Local syntax/configuration checks do not establish resolution of the reported hang.

## Current investigation

The supplied 0.38 (17) crash report shows stack exhaustion during recursive SwiftUI AppGraph/scene updates (over 1,700 recursion levels), entering AetherApp.body and Scene.commands. It does not establish the exact setter or prove a framework defect.

The mitigation removes preference ObservableObject observation from the App scene owner, moves appearance handling into window views, uses AppStorage for menu insertion, ignores redundant visibility writes and replaces SettingsLink with the openSettings action. These target the new scene/window feedback paths introduced in 0.38.

New build gate: launch the packaged app for 20 seconds in System/menu-visible and Dark/menu-hidden configurations. Unit tests alone did not exercise this path. Local Python syntax and configuration checks can run here; native launch/Swift tests remain pending an approved build. The CI runner uses macOS 15, so successful CI cannot prove compatibility with the affected macOS 27.2. Physical confirmation is required.

## Settings and reliability batch

- Persistent appearance, wallpaper colors, preview animation, menu-bar visibility, startup restoration and scene FPS.
- Per-display status and stop controls, pause reasons and missing-file/video recovery actions.
- Settings access from the playback panel, reset confirmation and diagnostic export errors.
- Tests added for real UserDefaults persistence, invalid saved values and preserving unrelated preferences on reset.
- 0.37 passed all 17 tests, including native Metal initialization, in GitHub Actions.
- 0.38 is local: Swift compilation, preference tests and manual UI/accessibility checks are pending.

## New in this batch

- Direct bundled-artwork application, playlists, menu bar and restoration.
- Persistent Done button and actual pixel-dimension notice.
- Beta Metal fog/ember compositing, speed, Fill/Fit, effect persistence and power policies.
- Developer ID helper and TestFlight feasibility guide in Packaging/DISTRIBUTION.md.
- Scene tests verify persistence, bundled resolution and Metal initialization when a GPU is available.

The Metal prototype supplies atmospheric effects, not a full scene layer editor. Physical Mac visual/performance testing remains required.

## Implemented locally

- Responsive gallery details: bounded media, narrow-window sheet, stacked display controls.
- Responsive Studio: no duplicate gallery inspector, compact media picker, readable long filenames.
- Accurate Fill/Fit preview using selected display aspect ratio.
- Loop edits refresh already applied wallpapers.
- Empty and unreadable media rejected before import; invalid dimensions and duration rejected.
- Inactive previews pause; gallery cards animate only the current preview.
- Sleep and thermal pause policies with wake display reconciliation.
- Removed disconnected assignments correctly; Maximum quality clears prior resolution limits.
- Asynchronous poster extraction with export progress.

## Validation status

- Catalog, bundled PNG decoding, plist parsing and version consistency: locally executable checks.
- Swift tests and ARM64 compilation: pending approved macOS Actions run; no Swift/Xcode toolchain in this workspace.
- 64 pause-condition combinations and invalid-media regression tests added, not yet executed.
- Window resizing, pointer input, sleep/wake and external-display behavior: pending physical Mac acceptance testing in QA_CHECKLIST.md.

## Production dependencies

- Apple Developer membership and distribution signing/notarization.
- Sandbox feasibility and App Store Connect setup if TestFlight is selected.
- Production update hosting and signed update delivery.
- Finished high-resolution wallpaper masters and animation assets; current bundled artwork remains concept previews.
- A full scene layer editor, advanced Metal effects and creator publishing remain future development.

This candidate is not yet a production release. No claim of complete UI or hardware testing is made.
