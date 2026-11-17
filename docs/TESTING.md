# Critical acceptance

Run on a Mac: `python3 Packaging/release-version.py --check`, `swift test`, `swift build --configuration release --arch arm64`. Do not trigger CI/release work without permission. Documentation-only audit did not run native tests.

| Behavior / scenario | Existing automated evidence | Remaining acceptance |
| --- | --- | --- |
| Imports preserve originals, failed import leaves library intact | ProductPolishTests, OriginalVideoPlaybackTests | sandbox panels, real codec matrix |
| Corrupt/duplicate state recovery; personal edits | ProductPolishTests, PipelineTests | real interrupted writes and filesystem failures |
| Catalog invalid/duplicate/hash/size checks; offline restart | RemoteCatalogTests, PipelineTests | offline physical restart with encrypted video |
| Encryption tampering and metadata protection | ContentProtectionTests | locked/lost Keychain, clean reinstall, permissions |
| Apply failure, looping/speed, display geometry | OriginalVideoPlaybackTests, PortraitDisplayTests, Batch41Tests | Spaces/Mission Control/Stage Manager, multi-display hotplug, sleep |
| Combined pause conditions | PlaybackPolicyTests | actual battery/Low Power/full-screen transitions |
| Playlists, units, overflow, shuffle, legacy state | AutomationModelTests, PipelineTests | real elapsed timers, DST/time-zone and wake |
| Responsive cards, inspector, rating sort | ProductPolishTests; capture utility | VoiceOver, keyboard, visual light/dark and all controls |
| Personal/catalog watermark and poster preservation | WatermarkTests | purchase/refund updates across displays |
| StoreKit purchase/pending/cancel/verify/restore/revoke | No end-to-end transaction test found | sandbox/TestFlight with appropriate Apple Account |
| Ratings/reports/deletion and optional events | Sorting only; no API end-to-end coverage found | success/offline/error/abuse, server deletion and retention |
| Mic deny/allow/stop, no upload | Scalar clamp test in ExpandedBatch42Tests | OS permission transitions and audio device changes |
| Resource lookup, categories, models | WallpaperModelTests, CategoryParityTests | final signed app resources/icon |
| Optional update feed | Manifest decoding only | URL policy, failed responses, distribution-specific flow |

## User lifecycle
No app sign-up/sign-in/sign-out/account-deletion feature exists: these scenarios are not applicable unless accounts are added. Test first-launch onboarding/skip, relaunch persistence, close/reopen and quit separately. On same-device reinstall test retained versus removed Application Support, defaults and Keychain; do not promise a reset. On a new device verify personal library is absent without manual transfer and Restore Purchases uses verified Apple transactions. Test community participation deletion success/failure and identifier retention; it is not app account deletion.

## Before a release
Complete physical-Mac [QA](../QA_CHECKLIST.md), reconcile [audit](AUDIT.md) discrepancies and check [release gates](../RELEASE_CHECKLIST.md). Confirm privacy answers match server collection and opt-in behavior; owner evidence is required for content rights. Capture screenshots from the exact build. Never equate fixture screenshots, model tests or a test ZIP with Apple approval or production readiness.
