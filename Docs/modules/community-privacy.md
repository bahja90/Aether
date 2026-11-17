# Community and privacy

Read [AGENTS.md](../../AGENTS.md) and [architecture](../ARCHITECTURE.md) first. Baseline and uncertainties are in the [audit](../CONTEXT_AUDIT.md).

## Purpose

GET ratings supplies aggregate values; POST ratings and reports send wallpaper IDs plus stars or bounded report text. POST events runs only when usage is enabled, which defaults off. Mutations send X-Aether-Client with a locally stored UUID. This is pseudonymous participation, not account authentication.

## Key files and interfaces

Paths without a prefix below are under `Sources/Aether/Services/`: CommunityStore.swift; Views/WallpaperActions.swift, DiscoverView.swift and SettingsView.swift.

`refresh/rate/report/recordDownload/recordActiveDay/deleteParticipation`; API base `https://aetherart.app/api/`.

## Dependencies

UI sorting/ratings/report controls consume this service. WallpaperLibrary records successful downloads. Server source/D1/admin configuration is absent here.

## Gotchas

DELETE participation disables sharing immediately; failure retains the ID for retry, success clears own ratings/ID and refreshes aggregates. Offline refresh keeps browsing usable and does not invent ratings. Resetting preferences can orphan access to earlier participation records.

## Change together

If changing endpoints, coordinate backend response/status contracts, identifier authorization, rate limiting, deletion retention and privacy disclosures. No live API deletion/transaction tests exist here. Review local-import exclusions, opt-out traffic and malicious/oversized responses; see ../CONTEXT_AUDIT.md.

See the [testing matrix](../TESTING.md) for coverage and physical acceptance.
