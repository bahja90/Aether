# Aether Engine 0.49 (41)

This update adds download/apply controls to wallpaper previews, five searchable tags per wallpaper, Aether/partner author attribution and Local attribution for personal imports. A successful download changes the arrow to a play/apply button. Details still let users choose the target display; the card shortcut applies to the first connected display named in its tooltip.

Video imports and catalog downloads must decode a real pixel buffer before entering the library. Existing desktop startup validation continues to keep the previous wallpaper until the new video is ready. Incompatible files receive encoding guidance. The decoded-frame check has a ten-second cancellation deadline.

Playback speed is restored from 0.5× through 2×, defaulting to 1×. Changes update active video players and previews; pause/resume, display restore and history retain the chosen rate. Older speeds below 0.5× are clamped. This uses original source frames and does not create interpolated frames. Low-frame-rate video can still look less smooth when slowed. Metal scenes continue to follow each screen's refresh rate automatically with time-based effects and existing power protections.

The duplicate top import control and Wallpaper Packs navigation are removed. Single-effect presets were already absent. Breathing Light remains decodable only to migrate saved libraries: it is omitted from rendering/editing. Supported layers are deduplicated when read and saved.

The watermark now contains the app icon and removal instructions. The footer offers a localized StoreKit price, processing state and verified Watermark Removed state. Restore remains in Settings. Revoked/unverified transactions cannot grant the unlock. Existing purchase observers remove the watermark from active desktops immediately.

Catalog originals no longer have Finder reveal or poster export actions, including after purchase. Personal imports retain poster export. Catalog downloads are AES-GCM encrypted at rest with a device-bound Keychain key. Hash/length verification binds them to the exact catalog asset. Legacy owned downloads migrate; personal source files are never migrated or removed. AVFoundation playback uses randomly named, owner-only session files; these are removed on normal quit and the next launch after a crash. This is protection against casual copying, not unbreakable DRM.

## Before final release

- Configure the non-consumable product `com.bahja90.aether.removeWatermark` in App Store Connect with the intended USD 4.99 base price and localized prices. The app never hardcodes a purchasable price.
- Verify real purchase, cancellation, pending approval, restore, refund/revocation and offline entitlements in StoreKit/TestFlight. No App Store Connect product or paid agreement changes are made by this source update.
- Replace public-original R2 URLs with a private bucket and authenticated, short-lived delivery before claiming download access is protected. Encrypting the app's cache cannot protect public URLs or stop screen recording. Watermark removal is a display entitlement, not an export entitlement.
- On physical Macs, test H.264/hvc1 video import, unsupported media, large-file memory use, encrypted-cache migration/relaunch, Keychain locking, multiple displays, purchase-driven live watermark updates and 0.5×/1×/2× playback.
- Review the native layout captures for narrow windows and the expanded footer. App Store submission is separate from this GitHub update.

## Validation

Regression tests cover authenticated encryption/tamper rejection, author fallback, tag limit/search/relaunch, legacy layer deduplication, speed bounds/pause/resume and real-frame import validation. Existing desktop video startup and refresh-rate timing tests remain. GitHub Actions runs the native Swift tests, unsigned Xcode archive, packaged-app launch smoke test and layout captures. Local Linux checks cover release metadata, project source membership and patch consistency; native validation requires the macOS runner.
