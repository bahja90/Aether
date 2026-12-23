# 0016 — Security check: untrusted files, "Support this art" and the build

Status: Accepted
Date: 23 December 2026
Evidence / owner approval: the owner asked on 23 December 2026 to "check the whole app and website for bugs, also make sure its safe against attacks, users cannt cheat around the support this art, make them both secured in todays standards … also any development should follow this practice".

## Context

Apple's December 2026 updates fixed many memory errors in ImageIO and CoreMedia that a prepared picture or video can trigger. Aether opens pictures, videos and Scenes made by other people. A copy of a catalog file could be imported as the person's own picture, macOS accepts purchases made in Xcode's StoreKit test as verified, and a refund did not reach the macOS desktop picture. In 2026 several GitHub Actions were hijacked by moving their version tags.

## Decision

- One entry point for media from outside, `UntrustedMedia`: allowed picture formats by content, at most 300 megapixels, movies without external references.
- `CatalogArtMatcher` compares files that have a catalog wallpaper's size with its SHA-256, at import, at launch and after each catalog check. A copy opens the catalog wallpaper; one already in the library sets the existing optional `contentOrigin` field to `catalog`. No file is changed, moved or deleted, and the field goes back when the catalog no longer has the file. This also applies to an artist's own file once it is published in the catalog.
- `PurchaseStore.grantsUnlock` also requires this app's bundle identifier and refuses the `.xcode` environment. Sandbox purchases stay valid for App Review and TestFlight. Entitlements are read again with every catalog check.
- The unused hook for an external video converter is removed: Aether starts no other program.
- `Packaging/security-check.py` and [SECURITY.md](../SECURITY.md) make the rules permanent.

## Alternatives considered

- Recognising similar pictures instead of identical files: rejected, it would mark people's own pictures by mistake.
- Letting `Library.json` decide what is catalog art: rejected, it is a file the person can edit.
- `CGImageSourceSetAllowableTypes` for the whole process: not used, it needs macOS 14.2 and would also limit AppKit's own images.
- Purchases verified by Aether's server: possible later together with separate files for supporters; it needs a website change and a new app version.

## Consequences

Camera raw, Photoshop, PDF and SVG files are refused as pictures. Purchases made with Xcode's StoreKit configuration no longer unlock the app; use sandbox or TestFlight. The rows S1 to S5 of the [QA checklist](../../QA_CHECKLIST.md) cover what unit tests can't.
