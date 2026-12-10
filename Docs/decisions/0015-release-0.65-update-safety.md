# 0015 — Release 0.65: upgrade steps, data-protection keychain, neutral folder import

Status: Accepted
Date: 10 December 2026
Evidence / owner approval: the owner approved the 0.65 scope, including the update safety plan ([plans/update-safety.md](../plans/update-safety.md)), on 10 December 2026 ("Approve all three groups"). On the same day he chose neutral wording for the folder import ("Neutral wording, no names").

## Context

Two problems in 0.64 appeared only after updating (widgets stuck on the placeholder, launch at login lost) and a development build met a keychain password prompt before any window appeared, because the catalog key was read from the login keychain on the main thread during launch (#37). The folder import named a third-party product in the menu and in messages (#44).

## Decision

- `UpdateCoordinator` runs at every launch: it compares the last run version and build, runs numbered upgrade steps once each, retries a failed step at the next launch and repairs widgets and launch at login after an update. Saved data is listed in [modules/saved-data.md](../modules/saved-data.md); a synthetic 0.64.15 data set in `Tests/Fixtures/0.64.15/` must keep loading.
- The catalog key moves to the data-protection keychain. An existing login-keychain key is copied once and left in place; a new key is created only when neither keychain has one; when the login keychain cannot be read the app fails the download instead of making a new key. The key is read on first use, off the main thread, never at launch.
- The shared widget data carries a schema version (`WidgetSnapshot`, one file compiled into both targets) and timelines refresh after 30 minutes.
- File → Import Wallpaper Folder… names no other product anywhere in the app.

## Alternatives considered

- A separate `AetherWidgetCore` package target and an XCUITest target, as the plan proposed: deferred. The shared `WidgetSnapshot` file gives the widget data tests in `swift test` without restructuring the Xcode project; UI tests stay manual rows in the QA checklist (UNVERIFIED whether they are needed in 0.66).
- Deleting the old login-keychain key after migrating: rejected, an older build installed side by side would lose access.

## Consequences

Every PR that changes saved data adds an upgrade step and a test. SwiftPM builds without the keychain entitlement fall back to the login keychain, as before. 120 Hz scrolling cannot be checked on the owner's 60 Hz MacBook Air.
