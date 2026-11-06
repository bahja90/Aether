# Aether 0.36 release candidate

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
- A Metal scene renderer, scene creation tools and creator publishing remain future development.

This candidate is not yet a production release. No claim of complete UI or hardware testing is made.
