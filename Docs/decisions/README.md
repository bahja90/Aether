# Architecture decisions

These are retrospective records of observed implementation, not invented historical approvals. Each seed is **Observed** at the audit baseline; motivations are inferred from code/comments unless explicitly evidenced. Unavailable historical alternatives are marked UNVERIFIED.

| ADR | Decision |
| --- | --- |
| [0001-native-macos](0001-native-macos.md) | Native macOS rendering |
| [0002-local-library](0002-local-library.md) | Local library and recoverable state |
| [0003-catalog-boundary](0003-catalog-boundary.md) | Publisher catalog and protected cache |
| [0004-storekit-entitlements](0004-storekit-entitlements.md) | Verified StoreKit authority |
| [0005-community-participation](0005-community-participation.md) | Pseudonymous community participation |
| [0006-content-provenance](0006-content-provenance.md) | Separate provenance from rights decisions |
| [0007-localization-and-design-tokens](0007-localization-and-design-tokens.md) | German/Arabic localization and shared design tokens (Accepted) |
| [0008-living-scenes-depth](0008-living-scenes-depth.md) | Living Scenes depth, cursor trail and clock (Accepted) |
| [0009-release-0.61-scenes-sync-widget](0009-release-0.61-scenes-sync-widget.md) | Scene packages, iCloud sync, widget, screen saver mode and backups (Accepted) |
| [0010-release-0.62-one-clock-and-settings](0010-release-0.62-one-clock-and-settings.md) | One clock, instant effects, Settings without duplicates, Maximum quality default (Accepted) |
| [0011-release-0.63-your-choice-wins](0011-release-0.63-your-choice-wins.md) | Your choice pauses playlists per display, Automation renamed Playlists, mirrors, spanned video, intro at login (Accepted); Popular by keeps (Proposed) |
| [0012-release-0.63.3-studio-for-artists](0012-release-0.63.3-studio-for-artists.md) | Painted effect areas, artist sliders, Scene preview clips, sound visualiser, calendar line (Accepted) |
| [0013-release-0.64-app-owned-startup-and-desktop-stand-in](0013-release-0.64-app-owned-startup-and-desktop-stand-in.md) | Start at login without the window, blurred macOS desktop picture, screen savers per display (Accepted) |
| [0014-release-process](0014-release-process.md) | Release cycles, local preflight on the Mac, App Store compliance check, update safety (Accepted) |
| [0015-release-0.65-update-safety](0015-release-0.65-update-safety.md) | Upgrade steps at launch, data-protection keychain for the catalog key, widget data schema, neutral folder import (Accepted) |
| [0016-release-0.65.6-security](0016-release-0.65.6-security.md) | Untrusted files, exact copies of catalog art, purchase checks, pinned build actions (Accepted) |
| [0017-release-0.66-clean-wallpapers-for-supporters](0017-release-0.66-clean-wallpapers-for-supporters.md) | Watermark inside public copies, originals from the server for a checked purchase (Accepted) |
| [0018-new-account-and-download-count-consent](0018-new-account-and-download-count-consent.md) | One script for the app's identity, consent for the download count (Proposed) |
| [0019-release-0.67-sound-colors-rules](0019-release-0.67-sound-colors-rules.md) | Effects from the Mac's sound, desktop clicks, colors, rules for apps, saved setups (Accepted) |

## Template for the next numbered record

```markdown
# NNNN — Decision title
Status: Proposed / Accepted / Superseded / Observed
Date:
Evidence / owner approval:

## Context
The concrete problem and constraints.

## Decision
The agreed choice, authority boundaries and scope.

## Alternatives considered
Real alternatives and why they were rejected; mark missing historical evidence UNVERIFIED.

## Consequences
Tradeoffs, migration/test requirements and follow-up work.
```

Never mark a proposal Accepted or fill in owner approval without evidence. Link superseding records and update relevant module docs in the same PR.
