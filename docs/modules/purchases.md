# Purchases
Purpose: one-time StoreKit support purchase removes catalog watermark.
Key files: Services/PurchaseStore.swift, WallpaperWatermarkView.swift; Views/PurchaseControls.swift; Packaging/MONETIZATION_AND_TESTFLIGHT.md.
Interfaces: start, refreshEntitlements, loadProduct, purchase, restore. Product ID: com.bahja90.aether.removeWatermark. Verified non-consumable current entitlements are authoritative; revoked/upgraded transactions do not grant unlock. Restore calls AppStore.sync only on explicit user action.
Gotchas: use localized StoreKit price, not a hardcoded price or local premium Boolean. Personal imports do not receive catalog watermark. Pending/cancelled/unverified purchases must not appear successful.
If changing purchase/UI, also check watermark on all displays, poster export, startup transaction updates, restore, refund and unavailable product.
Tests: WatermarkTests cover origin/pixels/persistence, not end-to-end StoreKit transactions. Sandbox/TestFlight purchase lifecycle requires manual acceptance. The app source does not establish live App Store pricing or submission status.
