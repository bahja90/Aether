# Purchases and watermark

Read [AGENTS.md](../../AGENTS.md) and [architecture](../ARCHITECTURE.md) first. Baseline and uncertainties are in the [audit](../CONTEXT_AUDIT.md).

## Purpose

StoreKit verified non-consumable transactions authorize watermark removal. Startup listens for transaction updates and reads current entitlements; explicit Restore calls AppStore.sync. UI uses the returned product/display price and exposes pending/error states.

## Key files and interfaces

Paths without a prefix below are under `Sources/Aether/Services/`: PurchaseStore.swift, WallpaperWatermarkView.swift; Views/PurchaseControls.swift and WallpaperActions.swift; Models/Wallpaper.swift.

`PurchaseStore.start/refreshEntitlements/loadProduct/purchase/restore`; product `com.bahja90.aether.removeWatermark`.

## Dependencies

Engine desktop watermark and Studio poster export depend on entitlement/origin policy. Personal imports are exempt under current model policy; downloaded packs retain provenance.

## Gotchas

Never grant entitlement from preferences, mock UI state, unverified transactions or client analytics. Recheck refunds/revocation and Apple Account changes. The intended one-time pricing model is not verification of any live storefront price.

## Change together

If changing purchase code, check current entitlements, cancellation, pending, unverified/wrong product, revoked/upgraded transactions and restore. Watermark tests cover origin/image policy, not real StoreKit transactions; TestFlight/sandbox verification is still required.

See the [testing matrix](../TESTING.md) for coverage and physical acceptance.
