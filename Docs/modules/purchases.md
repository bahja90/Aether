# Purchases and watermark

Read [AGENTS.md](../../AGENTS.md) and [architecture](../ARCHITECTURE.md) first. Baseline and uncertainties are in the [audit](../CONTEXT_AUDIT.md).

## Purpose

StoreKit verified non-consumable transactions authorize watermark removal. Startup listens for transaction updates and reads current entitlements; explicit Restore calls AppStore.sync. UI uses the returned product/display price and exposes pending/error states.

## Key files and interfaces

Paths without a prefix below are under `Sources/Aether/Services/`: PurchaseStore.swift, WallpaperWatermarkView.swift; Views/PurchaseControls.swift and WallpaperActions.swift; Models/Wallpaper.swift.

`PurchaseStore.start/refreshEntitlements/loadProduct/purchase/restore`; product `com.bahja90.aether.removeWatermark`.

Since 0.65.6 `grantsUnlock` holds every rule for a verified transaction: product, non-consumable, not revoked or upgraded, bought for this app's bundle identifier, and not from Xcode's StoreKit test (`.xcode`). Sandbox purchases count (App Review, TestFlight). `AppServices.checkSupportState` reads the entitlements again at launch and with every catalog check (6 hours), and the macOS desktop picture follows both a purchase and a refund.

`CatalogArtMatcher` recognises an exact copy of a catalog file by size and SHA-256. Importing one opens the catalog wallpaper; `WallpaperLibrary.recheckCatalogCopies` gives copies already in the library `contentOrigin = catalog`, and `WallpaperEngine.originDidChange` updates the displays (ADR 0016).

Since 0.66 the purchase also opens the originals (ADR 0017). `PurchaseStore.signedPurchase` is Apple's signed transaction, in memory only; `hasReadEntitlements` is false until StoreKit answered once. `CleanFileService` sends it to `aetherart.app/api/clean/pass` and downloads with the pass it gets. `AppServices.matchCopies` runs after a purchase, restore or refund, at launch and with every catalog check, and sets `PurchaseStore.cleanCopies` for the text in `PurchaseControls`. The watermark on the display follows StoreKit at once; the file follows when it has arrived.

## Dependencies

Engine desktop watermark and Studio poster export depend on entitlement/origin policy. Personal imports are exempt under current model policy; downloaded packs retain provenance.

## Gotchas

Never grant entitlement from preferences, mock UI state, unverified transactions or client analytics. Recheck refunds/revocation and Apple Account changes. The intended one-time pricing model is not verification of any live storefront price.

## Change together

If changing purchase code, check current entitlements, cancellation, pending, unverified/wrong product, revoked/upgraded transactions and restore. Watermark tests cover origin/image policy, not real StoreKit transactions; TestFlight/sandbox verification is still required.

See the [testing matrix](../TESTING.md) for coverage and physical acceptance.
