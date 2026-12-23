# 0017 — Clean wallpapers only for supporters

Status: Accepted
Date: 23 December 2026
Evidence / owner approval: the owner asked on 23 December 2026 that users can't cheat around Support This Art, was shown the plan "Aether: clean wallpapers only for supporters" and chose "Build now" the same day. Going live and removing the public originals each need his OK again.

## Context

The originals were public files and the app drew the watermark over them. The source code of the app and the website stays public (owner's decision), so the protection has to work when everybody can read it.

## Decision

- Public files have the watermark inside the picture, at the same resolution. The originals are private; Aether's website sends one only for a purchase whose Apple signature it checked itself (Aether-Website ADR 0004).
- The catalog stays version 3. `remoteAsset.url`, `sha256` and `byteCount` describe the public file; the optional `clean` describes the original. Older versions of the app ignore it.
- StoreKit still decides what the app shows. `PurchaseStore.signedPurchase` keeps Apple's signed transaction in memory and `CleanFileService` sends it to `https://aetherart.app/api/clean/pass`, only when an original is needed.
- Both versions use the existing encrypted cache, which is keyed by checksum. `WallpaperLibrary.matchCopies` replaces files after a purchase or a refund, and never before Apple's records were read once after launch.
- `Wallpaper.hasBurnedInMark` lives in memory only. It comes from the checksum of the file Aether opened, and is left out of `Library.json`, backups and catalogs.
- The app keeps drawing its watermark on every display. Where the mark inside the picture is fully visible, the drawn one lies over it (`BurnedInMark`), also above effects and the clock. The macOS desktop picture gets a drawn one only where the crop hides the one inside.

## Alternatives considered

- Only the mark inside the picture, none drawn: rejected, a crop, a portrait display or an effect can hide it.
- A secret in the app or hidden code: useless with public source code, and hidden behaviour is what App Review objects to.
- Smaller or blurred files for free users: rejected in the plan; free users keep the full resolution.
- One address with an expiry date per download: it can be passed on, and it isn't bound to a purchase.

## Consequences

- Removing the watermark needs the internet once per wallpaper. Everything already downloaded keeps working offline.
- An App Store Connect answer changes: Purchase History, linked, for app functionality.
- The mark's place is fixed by the published copies: `BurnedInMark.swift`, `Packaging/mark-wallpaper.swift` and the website's `dist/admin/mark.js` change together, with new copies.
- Someone who already has an original keeps it, and a screenshot or a file passed on by a supporter can't be prevented.
- A new app or product ID must also be set on the website (`APP_BUNDLE_ID`, `APP_PRODUCT_ID`).
- UNVERIFIED until the owner's Apple Developer account exists: a real purchase, restore and refund against the live server.
