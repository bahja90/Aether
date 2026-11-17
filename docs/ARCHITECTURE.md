# Architecture

Verified against repository main `6ce9cad` on 17 November 2026. Deployment state is not inferred from source. See [audit](AUDIT.md) for conflicts.

## Components and authority
| Component | Responsibility / authority |
| --- | --- |
| AetherApp, ContentView, preferences | Compose shared services and macOS windows; local interface preferences |
| WallpaperLibrary / RemoteWallpaperCatalog | Merge bundled/cached/remote metadata; preserve personal imports; validate downloads before cache replacement |
| WallpaperEngine / DisplayManager | Per-display assignments and active desktop windows; hardware UUID migration |
| OriginalVideoPlayback / VideoCompatibility | Decode, loop, speed and compatible playback copy; originals remain intact |
| AutomationManager | Local playlists, schedules and day/night rotation |
| PurchaseStore | Apple-verified StoreKit transactions alone authorize catalog watermark removal |
| CommunityStore | Calls external API; server response owns aggregate ratings; local ratings are only a UI cache |
| ProtectedCatalogCache | AES-GCM at rest and short-lived plaintext playback files |
| MetalSceneView / AudioReactiveMonitor | Static-art atmosphere and optional in-memory microphone loudness |

Published R2 manifest → validated catalog/cache → library → verified media download → encrypted cache → playback session → engine/display. Personal selected file → inspected/copied import → library → engine. Community API and StoreKit operate independently of desktop playback.

## Data lifecycle
Foundation Application Support/Aether stores Library.json, Automation.json, Catalog-cache.json, Wallpapers, EncryptedCatalog and PlaybackSession; sandbox builds resolve support within their container. UserDefaults holds settings, assignments/history and community identifier/own ratings. Originals outside managed storage are not deleted. Personal copies go to Trash; catalog deletion removes managed downloads and leaves the published item available.

Closing the window keeps playback running; quitting ends the playback session. Session plaintext is cleared at session start/end. Corrupt or duplicate-ID library recovery backs up the saved file. Normal restart uses retained state and cached assets.

There is no app sign-up, sign-in, sign-out, account deletion or cloud library sync. Deleting community participation is separate: DELETE must succeed before the local identifier is removed; failure retains it for retry and turns analytics off. Reinstalling the app alone is not a guaranteed data reset. Clean reinstall/removal and OS sandbox-container behavior need physical-Mac verification. New-device local libraries do not automatically sync; StoreKit Restore uses the Apple Account. The cache key is device-only, so copying encrypted files is not a supported migration.

## Trust, permissions and secrets
App Store entitlements enable sandbox, user-selected read/write, outgoing network and optional audio input. Microphone starts only on opt-in/OS permission; only a scalar loudness value is shared with rendering, no audio recording/upload. Cache key resides in macOS Keychain service com.bahja90.aether.catalog-cache, account AES-GCM-v1. Signing identity is supplied via AETHER_SIGN_IDENTITY; notary credentials use a Keychain profile, never source control.

X-Aether-Client is a locally generated pseudonymous identifier, not proof of authenticated ownership. Backend authentication, Access policy, rate limits, database and deletion enforcement are UNVERIFIED here because server source is not in this repository.

## External dependencies and failure
| Dependency | Failure effect |
| --- | --- |
| R2 HTTPS catalog/media | Refresh/download fails; last valid catalog/downloaded media remain usable |
| aetherart.app/api | Rating/report/participation operations fail visibly; gallery/playback remain usable; optional events may be lost |
| Apple StoreKit | Price/purchase/restore unavailable; no invented local unlock |
| Keychain | Protected cache cannot unlock; show recoverable error |
| Optional update feed | Check unavailable/fails; not a playback dependency |
| OS AVFoundation/Metal/displays | Unsupported media or device state may prevent playback; retain prior working assignment where possible |

The separate website/admin deployment, database configuration, real purchase totals and production retention metrics require a separate verified review.
