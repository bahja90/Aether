# Community and privacy

Read [AGENTS.md](../../AGENTS.md) and [architecture](../ARCHITECTURE.md) first. Baseline and uncertainties are in the [audit](../CONTEXT_AUDIT.md).

## Purpose

GET ratings supplies aggregate values; POST ratings and reports send wallpaper IDs plus stars or bounded report text. POST events runs only when usage is enabled, which defaults off. Mutations send X-Aether-Client with a locally stored UUID. Exception since 0.64.10: a finished catalog download sends `POST downloads` with `{"wallpaperID": …}` only, without X-Aether-Client and without cookies (`CommunityStore.downloadCountRequest`), so artists see real download numbers on their artist page (`https://aetherart.app/artist.html`, Help → Your Art (for Artists)…). The server counts it once per network, wallpaper and day (Aether-Website ADR 0003). App Privacy: Product Interaction is already declared in `PrivacyInfo.xcprivacy`; the App Store Connect answers must still list Product Interaction (owner to confirm before submitting 0.64, UNVERIFIED). This is pseudonymous participation, not account authentication.

## Key files and interfaces

Paths without a prefix below are under `Sources/Aether/Services/`: CommunityStore.swift; Views/WallpaperActions.swift, DiscoverView.swift and SettingsView.swift.

`refresh/rate/report/recordDownload/recordActiveDay/deleteParticipation`; API base `https://aetherart.app/api/`.

Since 0.65.6 all requests use a session of their own without cookies or a disk cache, and a redirect is followed only on the same host, so `X-Aether-Client` never reaches another server.

## Dependencies

UI sorting/ratings/report controls consume this service. WallpaperLibrary records successful downloads. Server source/D1/admin configuration is absent here.

## Gotchas

DELETE participation disables sharing immediately; failure retains the ID for retry, success clears own ratings/ID and refreshes aggregates. Offline refresh keeps browsing usable and does not invent ratings. Resetting preferences can orphan access to earlier participation records.

## Change together

If changing endpoints, coordinate backend response/status contracts, identifier authorization, rate limiting, deletion retention and privacy disclosures. No live API deletion/transaction tests exist here. Review local-import exclusions, opt-out traffic and malicious/oversized responses; see ../CONTEXT_AUDIT.md.

See the [testing matrix](../TESTING.md) for coverage and physical acceptance.


## 0.61 additions

- **iCloud sync** is off by default and uses the user's own iCloud key-value storage for favourites, playlists, effect settings and clock looks (ADR 0009). No Aether account.
- **Help → Report a Problem** opens an email to contact@aetherart.app. Optional diagnostics contain versions, Mac model, display sizes, settings, counts and the anonymised event log; never titles, display names, paths or media. The user sees the text before sending.

## 0.64.1 additions

- **Keeps (approved plan `Docs/plans/popular-by-keeps.md`):** `KeepTally` (UserDefaults `Aether.KeepTally.v1`, `Aether.KeepsReported.v1`; wallpaper IDs and seconds only) adds a minute per tick for each Aether wallpaper on a display, skips while the displays sleep, and reports a wallpaper once after 24 hours in total via `CommunityStore.recordKeep` (`POST /api/keeps`), only with Share Anonymous Usage on. `deleteParticipation()` calls `KeepTally.forget()`.
- `CommunityStore.keepCounts` comes from the optional `keeps` array of `GET /api/ratings`; `LibrarySort.popular` uses it first.


## Anonymous download count (with consent since 0.66.1)

A finished catalog download posts `{"wallpaperID": ...}` to `https://aetherart.app/api/downloads`, without a client identifier or cookies, only when **Count my downloads for artists** is on (`CommunityStore.countsDownloads`, `Aether.CountDownloads`; ADR 0018). The welcome's last page shows the switch, off; nothing is counted unless the person turns it on. Usage sharing (off by default) adds the identified usage event and doesn't depend on this switch. App Store Connect review notes and privacy answers must describe both.

## Purchase record (0.66)

When a supporter needs a wallpaper without the watermark, `CleanFileService` posts `{"transaction": "<Apple's signed transaction>"}` to `https://aetherart.app/api/clean/pass`, without a client identifier or cookies, and downloads with the pass it gets. The website keeps a keyed hash of the purchase number with the pass (one hour), a daily count and refunds, not the record. Nothing is sent without the purchase. Settings → About → Privacy, the purchase section and the privacy policy say so. App Privacy: **Purchase History**, linked, app functionality, not tracking (`PrivacyInfo.xcprivacy`); the App Store Connect answers must be changed before 0.66 is submitted.
