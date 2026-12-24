# Testing and release acceptance

Read [AGENTS.md](../AGENTS.md) before executing commands. This matrix reflects source inspection at the [audit baseline](CONTEXT_AUDIT.md); coverage means a test exists, not that it passed in this documentation session. There are 93 XCTest methods across 16 files. macOS frameworks and some GPU/display tests require a Mac; a skipped GPU test is not hardware acceptance.

## Authorized local checks

```sh
swift test
python3 Packaging/release-version.py --check
python3 Packaging/security-check.py              # Linux or Mac: the checked rules of Docs/SECURITY.md
python3 Packaging/appstore-compliance-check.py   # Linux or Mac: no hidden / environment-switched code in the App Store target
bash Packaging/preflight.sh                       # Mac: every automated check, results in build/preflight/
bash Packaging/preflight.sh --install-check       # also the installed copy and widget registrations
```

`preflight.sh` is the release candidate gate ([release process](RELEASE_PROCESS.md)); it runs on the owner's Mac instead of paid GitHub macOS runners.

Tests run on the owner's own Mac, so they must never change real system state: no macOS desktop picture (set `engine.syncSystemDesktop = false` on any `WallpaperEngine` that applies wallpapers), no login items, no files outside temporary folders. `preflight.sh` exits with the number of failed checks; when piping it into `tee`, use `set -o pipefail` or read the `RESULT` line. Its Release build is unregistered from Launch Services right after compiling, so it never leaves a stale record behind.

For an authorized unsigned build use the command in AGENTS.md. Native fixture capture is `python3 Packaging/capture-layouts.py "$(swift build --show-bin-path)/Aether" build/layout-captures`; visually inspect its results. It also captures every page at 13 MacBook screen sizes and every sheet at three of them, and fails when one is larger than the space between the menu bar and the Dock. Capture isolates library/automation fixtures, but this is not a fully isolated macOS user/Keychain/StoreKit environment. Use a dedicated test user for lifecycle or destructive tests. Existing workflow definitions describe additional checks; do not trigger them without permission.

## Critical scenarios

| Behavior / scenario | Automated coverage today | Acceptance still needed |
| --- | --- | --- |
| First launch, onboarding, import → download → Apply | Import/service parts in ProductPolish/Watermark/OriginalVideoPlayback tests | Full skippable onboarding and first wallpaper UI flow |
| Aether sign-up/sign-in/sign-out/account deletion | Not applicable: no Aether accounts | Confirm product copy does not promise accounts or sync; Apple Account changes are separate |
| Relaunch, favorites, edits, viewed state, assignments | AppPreferences, Pipeline, WallpaperModel, Watermark tests cover round trips and offline metadata | Real offline encrypted still/video restoration and sandbox paths |
| Reinstall, clean device, new Mac / Apple Account | No end-to-end tests | Verify uninstall variants, device-only Keychain behavior, no library sync, StoreKit restoration and revocation |
| Import preserves original; damaged/unsupported input keeps state | ProductPolish, OriginalVideoPlayback, PlaybackPolicy | Disk-full, permission denial, security-scoped sandbox selection, broad codecs and conversion timeout/cancel |
| Corrupt/duplicate library backup and recovery | ProductPolish tests | Backup/write failure, inaccessible directories; confirm no overwrite before backup |
| Catalog schema, duplicate/colliding IDs, bad refresh | RemoteCatalog, Pipeline, ContentProtection | Controlled HTTPS redirects, timeout, interruptions, cancellation and actual live catalog drift |
| Catalog/pack hashes, size bounds, invalid URLs | RemoteCatalog and ExpandedBatch42 validation tests | Network streaming limits, redirects, wrong length/hash and partial pack install against controlled host |
| Protected cache rejects wrong key/tampered data | ContentProtection cryptographic primitive test | Real Keychain denial/key loss, encrypted offline relaunch, session cleanup after crash, cache migration |
| Delete only owned copy; originals untouched | ProductPolish outside-library refusal test | Trash recovery, active assignment removal and shared catalog cache retention |
| Failed Apply keeps previous wallpaper; rates and source frames | OriginalVideoPlayback tests use generated fixtures/native player | Physical visible output, decode readiness, 0.5×–2×, loop edges and long-running memory/CPU |
| Fill/Fit, crop, portrait, display classification | Batch41, PortraitDisplay, WallpaperModel | Apple Silicon panel + external display, scaled/rotated modes, UUID migration, unplug/reconnect, Spaces/Mission Control/Stage Manager |
| Combined pause conditions, manual pause, Reduce Motion | PlaybackPolicy and Scene tests | Sleep/wake, battery, Low Power Mode, thermal pressure, foreground full-screen and physical refresh rates |
| Playlists, interval bounds, shuffle countdown, local day/night | AutomationModel, Batch41, Pipeline tests | Timer running across sleep, DST/time-zone change, disconnected target and missing media |
| Window reopen/menu preference stability, layout sizing | MainWindowCoordinator, AppPreferences, ProductPolish; fixture captures | Dock/menu-bar interaction, keyboard/VoiceOver, narrow/short windows, Light/Dark and long content |
| StoreKit purchase, cancel, pending, restore, revoked/unverified | No StoreKit transaction integration tests; watermark/origin policy has Watermark tests | TestFlight/sandbox verified transactions, launch refresh, refund/revocation, unavailable price/network and Apple Account switch |
| Ratings, reports, analytics default off | Rating sorting tested in ProductPolish; no HTTP contract tests | Real success/failure/invalid response, local-import exclusions, no events while opted out |
| Delete participation, retry on error | No automated API deletion tests | Server removes only intended records; failure keeps identifier and disables usage; success resets own state |
| Sound for effects (microphone, the Mac's sound), app rules, setups, colors, water rings | Release067 tests decisions, limits, saved data and color math | QA rows F9 to F13, S11, R10: real sound, permission, clicks, video looks, returning after a rule |
| Microphone explicit opt-in and denial/stop | ExpandedBatch42 clamps scalar samples | OS permission denial/revocation, missing input, stop during request and absence of audio retention/upload |
| Diagnostics and privacy | No complete privacy/export tests | Logs remain local/bounded; exports reviewed for personal names; privacy manifest and store disclosures match traffic |
| Resource packaging, versions, signing and releases | Existing workflows/scripts and Pipeline tests cover parts | Authorized signed artifact on clean Mac, App Store product/privacy configuration and current rights evidence |
| Optional update feed | No full production integration tests; both unconfigured/unbundled | Review security/redistribution and build-specific behavior before enabling |

Before any release run the applicable automated suite and physical acceptance above, then follow [the release process](RELEASE_PROCESS.md), the [QA checklist](../QA_CHECKLIST.md) and the [ship checklist](SHIP_CHECKLIST.md), checked against the [known stale entries](CONTEXT_AUDIT.md). Historical test counts and screenshots do not certify a newer binary or live backend. Record exact commit, artifact version/build, hardware, pass/fail/skip and remaining gaps. Never use real user data as fixtures.

## Launch smoke and memory check

`Packaging/launch-smoke-test.py` launches the real executable twice (System + menu bar, Dark without menu bar) for 30 s each. It fails if the main run loop stops producing heartbeats, if resident memory exceeds `AETHER_MAX_RSS_MB` (default 1024) or grows more than `AETHER_MAX_RSS_GROWTH_MB` (default 256) between 10 s and 30 s. It runs on pull requests (`community-validation.yml`, debug build) and in the release workflow (packaged build). It does not exercise a large personal library or long-running playback. Since 0.65 each run gets its own data folder (`AETHER_SMOKE_DATA_DIRECTORY`, SwiftPM build only) and an in-memory catalog key, so it never reads the Mac's real library or keychain (#38); `swift test` is isolated the same way (`AppDataLocation.isIsolated`).

## Remote layout review

`community-validation.yml` also prints compressed JPEG thumbnails of the 1440×900 page captures and details/toolbar captures into the job log between `BEGIN_THUMB name` / `END_THUMB` markers. Use these when the Actions artifact store is unreachable; the full PNG artifact remains the reference.

Localization: `DesignBatchTests.testTranslationsAreCompleteAndFormatSafe` checks German/Arabic key parity and format specifiers. Visual review of German text length and Arabic right-to-left layout on a physical Mac is UNVERIFIED.

## Measuring performance on a Mac (0.64.5)

The shared `AetherEngine` scheme runs (⌘R) the **Release** configuration without the debugger, so
memory and processor figures match what users get; a debug build with the debugger attached uses
noticeably more. To debug, set Edit Scheme → Run → Build Configuration to Debug and tick "Debug
executable". Help → Measure Performance runs a guided two-minute check (one minute with the window
open, then one with it closed) and says in its report which build it measured.
