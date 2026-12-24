# Architecture

Code baseline: `6ce9cad73c08f1bb632c167b8e794c54715945bf`, reviewed 17 November 2026. Product metadata: 0.53 (45). See [audit](CONTEXT_AUDIT.md) for scope and stale records. This describes implementation, not live-service or Apple-console verification.

## Components and authority

`AppServices` (started by `AppLifecycleDelegate` at launch, ADR 0013) owns the library, engine, display, automation, system and preference objects; `AetherApp` injects them into SwiftUI views. Most mutable services are `@MainActor`; diagnostics is an actor, downloads use async URLSession, and media preparation may use detached work.

| Data or operation | Authority / flow |
| --- | --- |
| Publisher artwork metadata | Validated remote R2 schema-v3 manifest; last valid disk cache then bundled bootstrap support offline startup |
| Personal media and edits | `WallpaperLibrary`; inspect/prepare → copy into owned storage → persist JSON; external originals stay untouched |
| Catalog bytes | HTTPS host-pinned download → exact byte count/SHA-256 → encrypted vault → private session playback copy |
| Screen placement | `DisplayManager` resolves hardware UUIDs; `WallpaperEngine` owns desktop windows and saved assignments |
| Playback | AVFoundation original-frame timing, native image views or optional Metal layers; OS state supplies suspension conditions |
| Rotation | `AutomationManager` reads local library availability and applies through the engine; it doesn't download missing entries |
| Watermark entitlement | Verified StoreKit non-consumable transactions; no local premium flag |
| Community aggregates/deletion | External API response; client keeps own rating cache and pseudonymous identifier in preferences |

```mermaid
flowchart TD
  R["R2 catalog and media"] --> V["Validate manifest and asset bytes"]
  V --> L["WallpaperLibrary"]
  I["Personal import"] --> P["Inspect and copy"]
  P --> L
  L --> C["Encrypted catalog cache"]
  C --> E["WallpaperEngine"]
  L --> E
  A["Local automation"] --> E
  D["Displays and OS state"] --> E
```

## Storage and lifecycle

Paths below are relative to macOS API-resolved locations; sandboxed App Store builds use their container equivalents. Do not hardcode an unsandboxed home path.

| Store | Contents and lifetime |
| --- | --- |
| Application Support / `Aether/Library.json` | Imported/downloaded entries, favorites, rates, viewed/first-seen state and effects; atomic writes |
| `Aether/Wallpapers/` | App-owned import copies, including compatible playback conversions |
| `Aether/Catalog-cache.json` | Last fully validated publisher manifest |
| `Aether/EncryptedCatalog/` | AES-GCM encrypted catalog originals; filename derived from asset hash |
| `Aether/PlaybackSession/` | Random readable playback files; cleared at session start and normal termination |
| `Aether/CatalogMedia/` | Download staging and legacy-cache migration source |
| `Aether/Automation.json` | Playlists, schedules, active playlist/countdown and day/night profiles |
| `Aether/Library-recovery-<UUID>.json` | Exact corrupt-library backup before recovery; saving disabled if backup fails |
| UserDefaults `Aether.*` | Preferences, assignments, history, onboarding, own ratings, community ID and usage opt-in |
| Keychain | Service `com.bahja90.aether.catalog-cache`, account `AES-GCM-v1`; device-only AES key, after-first-unlock access |
| Library / `Logs/Aether/Aether.log` | Local bounded diagnostics; can include artwork titles and display names |
| `Aether/ActiveSession` | Crash-recovery marker |
| External API / StoreKit | Community participation / Apple transaction history respectively; server retention and Apple state are outside this checkout |

- No Aether sign-up, sign-in, sign-out or account deletion exists. Apple Account purchases and community participation are separate lifecycles.
- Relaunch restores local state and materializes encrypted downloads without an online request. Corrupt JSON is backed up; imported files are rediscovered, but some metadata can need recovery.
- Deleting a personal entry moves only an owned copy to Trash; deleting a catalog download removes its local playback/cache as applicable. External originals are protected. This is not server deletion.
- Participation deletion sends `DELETE /api/participation`; only success clears own ratings and identifier. Failure retains the identifier for retry and disables usage sharing.
- Reinstall does not explicitly wipe data in code. Actual preservation depends on uninstall method, sandbox container and Keychain continuity: **UNVERIFIED on physical reinstalls**.
- A new device has no Aether sync or import restore service. The device-only cache key is not a portable backup. Purchase restoration relies on verified Apple transactions; copying encrypted cache alone is insufficient.
- Clearing local preferences before deleting participation can lose the identifier needed to target the old server records. No recovery/account login mechanism exists here.

## Permissions and secrets

App Store entitlements enable sandbox, user-selected read/write files, network client and audio input. Direct-test entitlements only declare audio input and do not establish sandbox equivalence. Imports balance security-scoped file access. Microphone or system-audio permission is requested only when the person enables that source; only a transient loudness and eight levels are retained, with no recording/upload path.

There are no R2 credentials or Aether account passwords in the client. Signing certificate/private key and notarization profile belong in Keychain, not source. `AETHER_SIGN_IDENTITY` names the signing identity. There is no in-app updater (removed in 0.64.15 after App Review guideline 5.6). The App Store target compiles with `APPSTORE`, which removes every capture/smoke hook, so the reviewed binary never changes behaviour from environment variables. Capture/smoke flags and build variables are listed in [build module](modules/build-release.md).

## External boundaries and failures

| Dependency | Failure effect |
| --- | --- |
| Public R2 host pinned in `RemoteWallpaperCatalog` | Refresh/download/thumbs can fail; previous catalog and playable local media remain |
| `https://aetherart.app/api/` | Ratings/reports/events/deletion fail or become stale; local wallpapers remain usable |
| Apple StoreKit | Product price/purchase/restore may fail; no invented entitlement or price fallback |
| Keychain | Protected downloads cannot decrypt; retained encrypted bytes may be retried |
| AVFoundation / Metal / OS display APIs | Unsupported decode, unavailable GPU or disconnect affects rendering; see test matrix |
| Unsupported video formats | Aether starts no external converter (0.65.6); media outside native/export support returns a recoverable import error |
| Optional update feed | Currently unconfigured; checks report status, with no updater installer implemented |

The community backend, D1 schema, Access admin protection, deployed website and server retention/rate limiting are **UNVERIFIED**: their source is not in this repository. [Security observations and discrepancies](CONTEXT_AUDIT.md) must be considered before changing those boundaries.
