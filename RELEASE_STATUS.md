# Aether release status

## Current build

Updated 24 December 2026:

- **0.67.0 (90)**, release candidate 1 of 0.67, 24 December 2026, for `develop`: the features the owner asked for after a comparison with the best wallpaper apps (see CHANGELOG). Mac results are recorded in the pull request. NOT archived or uploaded. 0.66.1 (89) is the build prepared for the first submission from the owner's new account; it is kept at `23a9075`.
- **0.66.1 (89)**, release candidate 2 of 0.66, 23 December 2026, for `develop`: what App Review needs for a first submission from the owner's new account (see CHANGELOG). Mac preflight at de758a4: 346 tests pass; only the installed-copy check fails, because 0.65.5 is installed. A trial switch to a made-up account passed the tests and the Release build. NOT archived or uploaded; a real purchase, refund and restore need the new account.
- **0.66.0 (88)**, release candidate 1 of 0.66, 23 December 2026, for `develop`: clean wallpapers only for supporters (plan approved by the owner the same day). Mac preflight on 23 December at `0c86e78`: all checks pass, 340 tests, 0 failures; the only code change after it is the blending in `Packaging/mark-wallpaper.swift`, which isn't part of the app and was checked by itself on the Mac. Preflight again at `bb2c341` (download count in tests): all checks pass, 340 tests, 0 failures. The website change is live, and the live catalog was switched to the 49 watermarked copies on 23 December 2026 (owner's OK); the app's own code accepts it (checked on the Mac). The 49 public originals were deleted the same day (owner's OK); one was still in Cloudflare's cache right after that. The private originals stay. A real purchase and refund against the server are UNVERIFIED until the owner has his own Apple Developer account. Not uploaded.
- **0.65.6 (87)**, release candidate 7 of 0.65, 23 December 2026, for `develop`: the security check the owner asked for (see CHANGELOG). Not uploaded: the owner removed the app from the old developer account on 21 December 2026 and will register his own. Mac test results are recorded in the pull request.
- **0.65.5 (86)**, release candidate 6 of 0.65, PR #59 into `develop`, 20 December 2026: the All Wallpapers grid removed from Discover at the owner's request (it would not scale to thousands of wallpapers); new All Wallpapers page with search and filters; grids load 60 cards at a time. The owner asked for it to be checked on his Mac, merged and uploaded to TestFlight (internal testing only, not submitted).
- **0.65.4 (85)** was uploaded to App Store Connect on 20 December 2026 (internal TestFlight only, not submitted).
- **0.65.4 (85)**, release candidate 5 of 0.65, on branch `claude/instant-next`, 19 December 2026: Next made instant at the owner's request (all screens and the widget change together, the next wallpaper decoded ahead of time). Tested live on the owner's Mac with both displays (debug build): both screens change in the same moment, 138–157 ms after Next. The widget part needs the TestFlight build (the debug build has no app group). The owner asked for it to be merged and uploaded to TestFlight (internal testing only).
- **0.65.3 (84)**, release candidate 4 of 0.65, PR #56, merged into `develop` as `a369d66`: the fixes from Claude's two-display QA pass of 0.65.2 (83) on the owner's Mac on 19 December 2026, approved by the owner ("fix everything"): lid close/open with an external display, blank desktop widgets while an app is in front, the connected-display count, and VoiceOver in the wallpaper pickers. Preflight on the owner's Mac passed (298 tests, App Store target Release build, launch smoke; only the install check failed, because 0.65.2 (83) was still installed). At the owner's request, archived on his Mac from `a369d66` and uploaded to App Store Connect at 20:33 CET on 19 December 2026 (upload only: not submitted, no TestFlight groups or beta review). The widget fix (non-removable full-colour container background) was checked on screen after the owner installed 0.65.3: the widgets keep their picture, title and buttons with an app in front, drawn in macOS's dimmed (monochrome) style like Apple's own widgets.
- **0.65.2 (83)**, release candidate 3 of 0.65 (PR #53, merged into `develop` as `26d8539`): fan art labelled openly and the anonymous download count stated in Settings, after App Review rejected 0.64.15 (79) and the 0.65.0 (81) beta again under 5.6 on 11 December 2026. Preflight on the owner's Mac passed (293 tests). With the owner's go-ahead on 11 December 2026: uploaded to App Store Connect, the matching catalog (fan-art notices on 26 entries) published on R2, the App Store Connect review notes, description, privacy answers and App Sandbox information updated, App Review answered, and 0.65.2 plus the Support This Art in-app purchase resubmitted with manual release: Waiting for Review. `main` is brought up to this release through PR #51 (`develop` into `main`, tag `v0.65.2` on `26d8539`). Open issues checked on 12 December 2026: #40, #41 and #44 are fixed in this build; #46 and #48 stay open for the next release.
- **0.65.1 (82)**, release candidate 2 of 0.65 (PR #52 into `develop`): the two fixes from Claude's QA pass of 0.65.0 (81) from TestFlight on the owner's Mac (update path, login launch after a restart, widget refresh, no keychain prompt and wallpaper-only memory 178 MB all passed; Arabic mirrors correctly). Not compiled on macOS yet (UNVERIFIED) until preflight. Real trackpad scrolling (A4) is still to be measured.
- **0.65.0 (81)**, release candidate of 0.65, on branch `claude/project-thread-jhnvjb` (pull request into `develop`), 10 December 2026: the approved 0.65 scope (update safety plan, #37, #38, #42, #43, #44, #45, #46, #48, #49). Linux checks pass (App Store compliance 0 errors, release metadata consistent). Preflight on the owner's Mac passed on 10 December 2026 (288 tests, App Store target Release build, smoke test), after one round of fixes found by the first run (a constant the test could not see, the missing "Drifting Fog" translation, a scrolling test fixture shorter than the 10 s the report judges); the only failed row is the install check, because 0.64.16 is still installed. Signing report (#46): the installed 0.64.16 widget extension shows no application or team identifier entitlement, to check again on the archived 0.65.0 (QA row R7/R8). Merged into `develop` (PR #50, merge commit `7122812`) and, at the owner's request, archived on his Mac and uploaded to App Store Connect on 10 December 2026 (upload only, not submitted). In the archive the widget extension carries the app group but no application or team identifier and no profile, as in 0.64.15 and 0.64.16 (#46; widgets worked in 0.64.16 from TestFlight). Next: the QA pass on the TestFlight build (issue #39 rows plus the 0.65 rows in QA_CHECKLIST.md). 0.64.16 (80) stays the build in App Store Connect until 0.65 passes QA.
- **App Review, 7 December 2026:** App Store version 0.54 (46) and the TestFlight builds 0.55 (47) to 0.64.13 (77) were all rejected under guideline 5.6, Developer Code of Conduct ("features that appear to have been intentionally hidden during the review process"). No feature was named.
- **0.64.16 (80)**, release candidate 2, on `develop` (PR #36), 9 December 2026: preflight on the owner's Mac passed (249 tests; only the known smoke failure #38). Archived on the owner's Mac and uploaded to App Store Connect at 21:19 CET at his request (upload only, not submitted). It fixes the two P1s from the RC1 QA pass (#40 supporters' lock-screen watermark after launch, #41 personal data in shared Scenes). The owner chose to let App Review finish on 0.64.15 (79), keep it unreleased (manual release) and ship 0.64.16 instead.
- **Release process adopted, 9 December 2026** ([Docs/RELEASE_PROCESS.md](Docs/RELEASE_PROCESS.md), PR #35): release cycles on `develop`, one QA pass per release candidate, tests on the owner's Mac with `Packaging/preflight.sh`, GitHub CI Linux-only. 0.64.15 is treated as release candidate 1 of 0.64 ([QA plan](Docs/plans/rc-0.64.15-qa.md)); fixes found in that pass go into 0.65.
- **0.64.15 (79)** was merged into `main` on 9 December 2026 (PR #34, merge commit `2ec14fd`), at the owner's request, so `main` matches the build in App Review. It was on branch `claude/project-thread-5wd4lt`: 0.64.14 with the unused in-app updater deleted, and the capture and smoke-test hooks compiled out of the App Store target (`APPSTORE`). Built on the owner's Mac on 9 December 2026: `swift build` OK, all 249 tests in `swift test` pass, Release archive (team W95S79WDG5) OK. The archived binary contains no `AETHER_`, `AetherUpdateFeedURL` or `UpdateManifest` strings. Uploaded to App Store Connect from the command line the same day. With the owner's go-ahead, the App Store version record was renamed from 0.54 to 0.64.15, build 79 replaced build 46, a reply explaining the removals was sent to App Review, and submission a67eab9d (0.64.15 plus the Support This Art in-app purchase) was resubmitted on 9 December 2026: Waiting for Review. Not merged into `main`. The owner chose to keep the 26 catalog wallpapers from GTA VI, Elden Ring and Phantom Blade Zero (no licence on file).
- **0.64.14 (78)** is on branch `fix/0.64.14-dock-reopen-widget`, from the owner's report on 9 December 2026: after a restart (Aether started at login, no window) the Dock icon did nothing until Aether was force-quit; the desktop widget's title and buttons were cut at its edges. Both fixed. Not merged into `main` (needs the owner's go-ahead); not compiled on macOS yet (UNVERIFIED); `swift test` not run.
- **0.64.13 (77)** is on `main`, merged on 5 December 2026 at the owner's request (PR #33, `[skip ci]`) for upload to TestFlight from Xcode. It is 0.64.12 plus the fixes from Claude's full recheck of 0.64.11 on the owner's Mac (lights drifted by Core Animation, no redraw every 3 seconds, fresh previews of edited pictures, VoiceOver card action, storage labels). In the recheck (Release, 30 s each) idle processor use with the window open went from 14% to 3.6% and all 246 tests passed, measured on top of 0.64.11 without 0.64.12. 0.64.13 as a whole is not compiled on macOS yet (UNVERIFIED).
- **0.64.12 (76)** is on branch `feature/0.64`: entering a name (clock greeting, Studio artist name) now ends with Return or a click elsewhere, stops the blinking cursor and shows "Name saved"; a click outside any text field ends its editing (from the owner's test, 5 December 2026). Not compiled on macOS yet (UNVERIFIED).
- **0.64.11 (75)** is on branch `feature/0.64`: fixes the 3 "Cannot find 'actions' in scope" errors in DiscoverView that stopped 0.64.10 building on the owner's Mac (5 December 2026). Not compiled on macOS yet (UNVERIFIED).
- **0.64.10 (74)** is on branch `feature/0.64`: anonymous download counts for artists (wallpaper ID only) and Help → Your Art (for Artists)…. The artist page, migration `0006-artist-access.sql` and the privacy policy text are on Aether-Website `feature/0.64` (40 tests pass), not deployed. Before submitting 0.64: the App Store Connect privacy answers must list Product Interaction (already in `PrivacyInfo.xcprivacy`), and `RESEND_API_KEY` must be set for artist sign-in (UNVERIFIED). Not compiled on macOS yet (UNVERIFIED).
- **0.64.9 (73)** is on branch `feature/0.64`: always opens on Discover, Free Up Space shows its progress and result, small copies of imports for a quicker Library, cards that redraw only when they change. Not compiled on macOS yet (UNVERIFIED); `swift test` not run.
- **0.64.8 (72) owner's test, 5 December 2026:** built and ran. Opened on Playlists after installing (fixed in 0.64.9); Free Up Space showed no response (fixed); Library took about a second (improved); scrolling still a little choppy (improved, to be re-checked); the details panel scrolls with the trackpad (confirmed).
- **0.64.8 (72)** is on branch `feature/0.64`: fixes from Claude's full walkthrough of 0.64.7 (whole-word moods and seasons, filter count and sort check mark, Community empty page, faster small cards, details panel and Library page fixes, American spelling, translated labels, violet links, window commands). Not compiled on macOS yet (UNVERIFIED); `swift test` not run.
- **0.64.7 (71), walkthrough by Claude on the owner's Mac (computer use), 5 December 2026:** every page and Settings section opened; cards no longer reload when scrolled back to (fix confirmed). Found: Winter Picks matched "Vice", Calm matched 30 of 49 wallpapers, no sign that a filter is on, no check mark in Sort, untranslated and mixed-spelling labels, blue links, History and Studio titled "Aether Engine", slow downloaded cards. All fixed in 0.64.8. Not tested: Apply/Try on the desktop (to keep the owner's wallpaper), the menu-bar menu, the widget.
- **0.64.7 (71)** is on branch `feature/0.64`: card pictures kept on disk and decoded at card size, no placeholder flash, freed memory returned after the window closes. Not compiled on macOS yet (UNVERIFIED).
- **0.64.6 (70), tested by Claude on the owner's Mac (computer use), 5 December 2026:** built and ran as a Release build. Full Measure Performance run: window open 569 MB average / 649 MB peak, 95.2% of frames on time (met), 26% processor; wallpaper only 293 MB average / 347 MB peak (250 MB target not met), 1% processor. Cards reloaded (downloaded again) when scrolled back to. Newly opened windows could not be captured later in the session (the display had most likely gone to sleep on battery): UNVERIFIED, not treated as a bug.
- **0.64.6 (70)** is on branch `feature/0.64`: 0.64.5 with the build fix (`PerformanceCheck.shared` was missing). Not compiled on macOS yet (UNVERIFIED).
- **0.64.5 (69) owner's build, 5 December 2026:** failed with 2 errors, both from the missing `PerformanceCheck.shared`.
- **0.64.5 (69)** is on branch `feature/0.64`: the complete 0.64 with fixes from the owner's test of 0.64.4 (clock keeps time while paused, whole watermark on the lock screen, guided performance check, ⌘R runs Release). Not compiled on macOS yet (UNVERIFIED).
- **0.64.4 (68) owner's test, 5 December 2026:** compiled and ran (debug build). The lock screen showed the chosen screen saver instead of the wallpaper (fix confirmed), with the watermark cut off at the left. The desktop clock lagged three minutes while the wallpaper was paused on battery. Measure Performance (28 s, 3 s window closed, video wallpaper paused): window open 644 MB average, 767 MB peak, 59% processor, 84.6% of frames on time, longest pause 283 ms; window closed 612 MB (too short to judge). `swift test` result: not reported.
- **0.64.4 (68)** is on branch `feature/0.64`: the complete 0.64 with fixes from the owner's test of 0.64.3 (lower memory, the shader prepared once, the screen saver on the lock screen, choosing a screen saver switches it on). Not compiled on macOS yet (UNVERIFIED).
- **0.64.3 (67) owner's test, 5 December 2026:** compiled and ran on the owner's MacBook Air (Mac15,12, macOS 27.2.1) as a debug build from Xcode. Activity Monitor: Aether Engine 755.5 MB, VTDecoderXPCService 291.5 MB. Measure Performance (35 s, stopped early, on battery, still wallpaper paused): window open 709 MB average, 806 MB peak, 66% processor average, 87.1% of frames on time, longest pause 278 ms; wallpaper only 505 MB average, 694 MB peak, 26% processor. All targets NOT met. The chosen screen saver did not show (the idle switch was off by default, and macOS's lock screen showed the wallpaper). `swift test` result: not reported.
- **0.64.3 (67)** is on branch `feature/0.64`: the complete 0.64 in one build, at the owner's request ("don't give me the app in stages"). It is 0.64.2 plus Help → Measure Performance, the last 0.64 item. Not compiled on macOS yet (UNVERIFIED); the owner builds it in Xcode and runs `swift test`. Measured figures: none yet (UNVERIFIED until the owner runs the check).
- **0.64.2 (66)** is on branch `feature/0.64`: 0.64.1 plus the Screen Saver page moved to the sidebar and a clear (not blurred) macOS desktop picture, watermarked unless removed. Not compiled on macOS yet (UNVERIFIED).
- **0.64.1 (65)** is on branch `feature/0.64`: 0.64 (64) plus stage 2 (mood, size and artist filters, seasonal picks and New This Week, Popular by keeps, a Focus filter option to resume playlists). The owner built it in Xcode and ran `swift test` on 5 December 2026: 0 errors, 0 failures (test count not recorded). Feature checks on the owner's Mac (restart, login screen, screen savers, effects after minimising): UNVERIFIED. The website part is on Aether-Website `feature/0.64` (30 tests pass), not deployed; it needs D1 migration `0004-keeps.sql` first.
- **Focus point on upload** (approved plan `Docs/plans/focus-point-on-upload.md`, 5 December 2026) is built on Aether-Website `feature/0.64`: the artist marks the subject on the submit page, the reviewer can move it on the review card, the owner can mark existing wallpapers in the Library, and published entries carry `focusPoint`. No app change (0.63+ already reads it). 35 website tests pass; checked in a headless browser with the API stubbed. Not deployed; it needs D1 migration `0005-focus-point.sql` first, after `0004`.
- **0.64 (64)** is on branch `feature/0.64`: stage 1 of 0.64 (starting at login without the window, the blurred macOS desktop picture, a screen saver per display, effects waking up at once, the widget picture, clearer words). Not compiled on macOS yet (UNVERIFIED); the owner builds it in Xcode and runs `swift test`. One paid macOS check is planned for the finished 0.64, preferably after 1 January 2027.
- **0.63.6 (63)** is on `main`, merged on 4 December 2026 with the owner's go-ahead (PR #32, which also brings in 0.62 and 0.62.1 from PR #31). It is 0.63.5 (62) with two expressions split up so they type-check in time: the paid macOS check of 0.63.5 (CI run 47428004174) failed at `swift test` for that reason alone. It compiles on macOS and all 198 tests pass: CI run 47428526708 on 4 December 2026 (tests, App Store Release build, preview build, 30-second launch check with memory at most 177 MB). Archive and upload to App Store Connect / TestFlight: by the owner, in Xcode; not done yet (UNVERIFIED).
- **0.63.5 (62)** is on branch `feature/0.63`: 0.63.4 (61) plus the clearer effect-area painter (starts empty, live effect, brush outline, numbered steps, undo). The owner asked to push it on 4 December 2026; his own test run of it was not reported. The paid macOS check (CI run 47428004174) failed: two expressions took too long to type-check on GitHub's Mac. Fixed in 0.63.6 (63).
- **0.63.4 (61)** is on branch `feature/0.63`: 0.63.3 (60) plus the fix for a crash when the main window closes (seen by the owner at 21:22) and a SwiftUI publishing warning. The owner ran `swift test` on 4 December 2026 at 21:27: it compiled and all 198 tests passed, including the new closed-window test. Closing the window in the running app: not reported yet (UNVERIFIED).
- **0.63.3 (60)** is on branch `feature/0.63`: stage 2 of 0.63 (painted effect areas, artist sliders, Scene preview clips, sound visualiser, calendar line). The owner ran `swift test` on 4 December 2026 at 21:13: it compiled and 196 of 197 tests passed, including all new 0.63.3 tests (recording a real preview clip among them). The one failure was an older test that expected 14 effects; it now expects 15 (fixed on the branch afterwards). Trying the new features in the running app: not reported yet (UNVERIFIED). The website part is draft PR #15 on Aether-Website (not merged, not deployed). App Privacy: calendar data is read on the Mac only and not collected, so the App Privacy answers don't change (to confirm before submitting, UNVERIFIED).
- **0.63.2 (59)** is on branch `feature/0.63`: 0.63.1 (58) plus editing for playlists that follow favourites (add gives a heart, × takes it away, switch to a hand-picked list). The owner ran `swift test` on 4 December 2026 at 17:24: it compiled and all 187 tests passed. Trying the new editor in the running app: not reported yet (UNVERIFIED).
- **0.63.1 (58)** is on branch `feature/0.63`: 0.63 (57) plus the Playlists redesign and the fixes from the owner's testing (blue previews, preview pixel size, two Swift 6 warnings). The owner built it in Xcode on 4 December 2026 at 17:10 (Build Succeeded; remaining notes: the widget's "not stripping binary because it is signed" and Xcode's "Update to recommended settings", left unapplied) and ran `swift test` at 17:10: all 187 tests passed. The Playlists redesign has not been tried in the running app yet (UNVERIFIED). Tests run with `swift test`; the Xcode project has no test target.
- **0.63 (57)** (stage 1 of 0.63) is on branch `feature/0.63`, built on 0.62.1. The owner built it in Xcode on 4 December 2026 at 16:39: Build Succeeded with 3 warnings (two NSEvent Sendable warnings, fixed on the branch afterwards for 0.63.1; one "not stripping binary because it is signed" note for the widget, harmless). The owner ran `swift test` the same day: 186 tests, 185 passed, 1 failed (`ProductPolishTests.testPreviewCacheDownsamplesWithoutChangingSource`: a 1600-pixel preview reported 3200 pixels because `NSImage(cgImage:size:)` reports Retina pixels; previews now use an `NSBitmapImageRep` with the real size, fixed on the branch for 0.63.1). The Xcode project has no test target, so ⌘U does nothing there; tests run with `swift test`. One paid macOS check runs on the finished 0.63. Not merged into `main`; that needs the owner's go-ahead.
- **0.62.1 (56)** is on branch `feature/0.62`: 0.62 (55) plus "Author" renamed to "Artist" in the app's text. It compiles on macOS and all 174 tests pass: CI run 47309075542 on 4 December 2026.
- **0.62 (55)** was on branch `feature/0.62` (draft PR #31). It compiles on macOS and all 174 tests pass: CI run 47303867228 on 4 December 2026 (the first run, 47303383238, failed because the gallery view took too long to type-check; it was split into smaller views). Not merged into `main` yet; that needs the owner's go-ahead.
- **0.61 (54)** passed its macOS check on 3 December 2026 (Actions run 47128959879) and was merged into `main` on 4 December 2026 (PR #30, merge commit d60d07b, `[skip ci]`).
- Upload of 0.61 or 0.62 to App Store Connect and TestFlight: not yet recorded here (UNVERIFIED).

## App Store Connect status

This section is history: the app record below was removed on 21 December 2026 after a third 5.6 rejection (0.65.2 (83)). The next submission is a new app under the owner's own account, see [Docs/NEW_ACCOUNT.md](Docs/NEW_ACCOUNT.md).

Updated 2 December 2026 (app ID 6832689357, bundle `com.bahja90.aether`):

- **0.54 (46) submitted for App Review together with the in-app purchase** "Aether Engine Support This Art" (`com.bahja90.aether.removeWatermark`). Release option: Manual. 0.53 (45) was cancelled from review (it lacked the purchase and had the Dark-mode bug); the same version record was renumbered to 0.54.
- Build 46: export compliance answered "None of the algorithms" (Apple OS encryption only: HTTPS and CryptoKit AES-GCM). Also submitted to TestFlight beta review.
- Store screenshots replaced with 0.54 captures (Discover, Studio; 1280×800) from the CI store-screenshot pass. Description adds the display map, Apply to All Displays and German/Arabic interface. Review notes name 0.54 (46) and the purchase.
- Age ratings: answered Apple's new Shared Location and Dating questions (No). Result unchanged (13+ global; regional variants).
- Availability: **China mainland removed** (174 regions). It requires an ICP filing, a security assessment and an AI-generated-content filing that the publisher does not have.
- App Accessibility: draft declares Dark Interface and Reduced Motion for Mac; Apple publishes it after a version is live. VoiceOver is not declared until verified end to end.
- App Privacy (published 16 Nov): Other User Content, Device ID, Product Interaction, linked, for App Functionality and Analytics; matches the app's Settings text and the website policy.
- Subtitle changed to **"Living Wallpapers for Mac"** (owner-approved 2 Dec 2026; previously "Wallpaper Engine for Mac", another product's name). App Information changes ship with the next version Apple processes.
- **Content Rights — deferred by owner decision (2 Dec 2026):** the declaration stays "does not contain, show, or access third-party content" for now. Revisit it once the app reaches a mature, fully tested stage with all planned features in place, and before the publisher-pack importer (third-party manifests) ships outside preview. Until then keep that importer preview-only.
- Follow-up for the next build: add `ITSAppUsesNonExemptEncryption = NO` to the App Store Info.plist so the export-compliance question is answered automatically.

## Published 0.43 build 22 evidence

- Source commit `434221f8f92433cdabf491d41576812800afd62d`; Actions run `42410771528` succeeded on macOS 15.
- All 57 tests passed with zero failures. Both 30-second main-loop probes passed (28/29 responsive samples); Apple Silicon release compilation, packaging and ad-hoc signature verification passed.
- App artifact `Aether-0.43-22-arm64`, ID `13589476458`, outer ZIP SHA-256 `e84eebbdf34a2b90b820134864d5605027b217270f4de2960b93e0c18b7d9d83`.
- Layout artifact `Aether-0.43-layout-review`, ID `13589002901`, contains 80 generated images. Those images are not reported as visually reviewed in this publish. Physical sidebar, scaling and accessibility acceptance remains pending; prior Dark-mode contrast concerns are not fixed by this update.
- Exactly one macOS build was triggered. The result-documentation commit uses `[skip ci]` and triggers no additional build.

## 0.43 scope and approval record

- Supports all 25 reference genre labels as source metadata, grouped into 13 main categories plus Unspecified for browsing/assignment. The owner's category-consolidation request supersedes the earlier exact-sidebar-parity plan; see CATEGORIES.md.
- Preserves existing saved metadata via explicit category migration and legacy search aliases; bundled catalog uses canonical labels.
- Personal tools remain above the long scrollable Categories section. Static/Animated filters are unchanged.
- Six new category regression tests cover source names/count, compact-group coverage, preservation of granular styles, persistence/navigation, legacy migration and unknown-value handling.
- Owner approved the consolidated 0.43 publish on 2026-11-07. Its release commit authorizes one macOS build. Native results must be checked in that workflow; this note does not authorize any rerun.
- This publish does not include the subsequent recommendations for Dark-theme fixes, secondary style-tag editing, card metadata enhancements or new production artwork. Known 0.42 visual review concerns remain open.

## Published 0.42 build 21 evidence

- Source commit `b65c9aa22ecbcd1b7633bc345eff2c653da828ec`; approved Actions run `42407281605` succeeded on macOS 15.
- All 51 Swift tests passed with zero failures; both 30-second responsiveness probes passed (27/28 observed heartbeats).
- Release compilation, icon conversion, ad-hoc signing verification and packaging passed. Existing AVFoundation deprecation warnings remain; this is not a warning-free build.
- App artifact `Aether-0.42-21-arm64`, ID `13587089173`, SHA-256 `2225f6750b97097290ed6c86426455567d2fb22eb1f86607ae2a75ea534af2a2` (outer Actions artifact ZIP).
- Layout artifact `13587902080` contains 80 captures. Downloaded and spot-checked compact Studio and gallery samples, not an exhaustive interactive review.
- Actual content sizes differ from requested heights: 820×598, 1024×640, 1440×684, 1920×684 points. The runner's virtual screen constrained sizing, so this does not establish correctness at 1440×900/1920×1080 or the 560-point minimum.
- Spot-check flagged Dark-theme contrast/readability for follow-up. Bottom-scroll captures also require manual confirmation of full scroll reach; do not infer all controls are verified from a completed capture pass.
- Real microphone/hardware, controlled-host pack downloading, portrait/scaled physical monitors and production signing/notarization remain unverified.
- Exactly one macOS build was triggered for this publish. The documentation evidence update uses `[skip ci]` and does not authorize another build.

The notes below preserve the pre-build candidate state; this evidence section supersedes their pending-build statements.

## 0.42 approved test publish

Expanded scope is tracked in `BATCH_0.42.md`: Anime, history/restore, thumbnail-based bulk storage, loop-seam preview, static crossfades, process diagnostics, experimental scene layers/microphone response and publisher-pack importing. Signing is prepared, not performed; hosted/licensed production content is not supplied.

The release workflow now includes an isolated 80-image native capture pass. It has not run. Screenshots require human review; this does not automatically certify layouts. Additional Swift tests are pending native execution, and live pack servers/audio hardware have not been tested here.

- Main workspace and playback status are separate vertical layout regions. Removed the geometry-sized content frame that could extend beneath the status bar.
- Studio pins Apply/Export actions below its scrolling editor; compact detail-sheet height follows available space.
- Window/inspector decisions use logical points; minimum main window is 820 × 560 points. An expanded assignment list is height-bounded.
- Multi-file imports/drop, import progress, off-main file copying/palette extraction, bounded image previews, library context actions and improved onboarding.
- Save failures are surfaced; unreadable state is backed up before recovery; deletion refuses files outside the app-owned library.
- New ProductPolishTests cover layout policies, import persistence/failure cleanup, library recovery, source protection and thumbnail downsampling. Native test execution is pending.
- This Linux environment has no Swift/Xcode or macOS window server. Visual correctness, native compilation and scaled-display checks remain unverified until the approved macOS build and physical Mac testing.
- Owner approved publishing on 2026-11-07. The consolidated release commit authorizes one Actions build; check that commit's workflow for final results before downloading. No rerun is authorized by this note.
- Local validation passed: catalog/example JSON, Info.plist/privacy manifests, version consistency, packaging shell syntax and Python syntax. `swift test` could not run (`swift: command not found`); the new Swift tests are not reported as passed.
- Isolated tree-sitter Swift grammar validation passed for 62 source/test files after the expanded implementation; this does not type-check Apple APIs or compile Metal on a Mac.
- Final local checks also passed workflow YAML/release-build gating, microphone declaration/entitlement and pack-schema example JSON. The suite now contains 51 test methods; these are present, not reported as executed. No GitHub minutes have been used for this batch.

## Latest published evidence: 0.41

- Commit `169dec25c33a94f6bf5bf592557fc06305d7f98d`; Actions run `42403032420` succeeded on macOS 15.
- 34 Swift tests passed and both 30-second main-run-loop responsiveness probes passed; icon packaging succeeded.
- Artifact: `Aether-0.41-20-arm64`. This does not validate new 0.42 changes or every screen configuration.

## Historical investigation notes

The sections below record earlier candidate work and test limitations at the time; they do not supersede the current validation status above.

## Current batch

- Saved per-display crop anchors across static/video/Metal pipelines, library sorting and local-time day/night profiles.
- Automation scheduling remains active with the main window closed.
- System remains the default appearance, following macOS automatically; Light/Dark explicitly override it.
- New Swift tests and renderer visual checks are pending. This is a local batch, not a published build.
- Review portrait display-mode orientation, long-edge resolution classification, orientation-aware asset validation and matching wallpaper variants.
- Cap portrait previews to usable heights and explain the cropping difference between Fit and Fill.
- Add an original app-icon PNG and native macOS ICNS packaging; actual ICNS generation runs on the macOS build runner.
- Add portrait resolution/rotation/variant regression tests. Physical vertical-monitor testing remains pending.
- Add explicit Dock reopen handling and a main-window coordinator shared with the native status menu.
- Register the SwiftUI openWindow action for a named main scene; exclude Settings and desktop windows from reopening.
- Preserve wallpaper playback while closing the last window and avoid repeated session initialization when a new window appears.
- Add native tests for hidden-window reuse and recreation requests after closing.
- Swift compilation, tests and physical Dock/menu interaction checks are pending. No new publish/build has been performed.

## New evidence and mitigation

The supplied 0.39 process sample captures all 1,186 main-thread samples within run-loop SwiftUI view/app graph and menu/status-host work. The footprint is 2.3 GB. It supports UI update livelock rather than waiting for a decoder, but cannot prove a single application setter or Apple framework defect.

0.40 removes MenuBarExtra, keeps an AppKit status item, limits model observation to views/commands and applies guarded window appearance directly. The native menu is built only when opened. Startup tests now require repeated main-run-loop heartbeats instead of merely process survival.

Swift compilation, native menu interaction, memory behavior and responsiveness on macOS 27.2 remain pending. The CI environment is macOS 15. Local syntax/configuration checks do not establish resolution of the reported hang.

## Current investigation

The supplied 0.38 (17) crash report shows stack exhaustion during recursive SwiftUI AppGraph/scene updates (over 1,700 recursion levels), entering AetherApp.body and Scene.commands. It does not establish the exact setter or prove a framework defect.

The mitigation removes preference ObservableObject observation from the App scene owner, moves appearance handling into window views, uses AppStorage for menu insertion, ignores redundant visibility writes and replaces SettingsLink with the openSettings action. These target the new scene/window feedback paths introduced in 0.38.

New build gate: launch the packaged app for 20 seconds in System/menu-visible and Dark/menu-hidden configurations. Unit tests alone did not exercise this path. Local Python syntax and configuration checks can run here; native launch/Swift tests remain pending an approved build. The CI runner uses macOS 15, so successful CI cannot prove compatibility with the affected macOS 27.2. Physical confirmation is required.

## Settings and reliability batch

- Persistent appearance, wallpaper colors, preview animation, menu-bar visibility, startup restoration and scene FPS.
- Per-display status and stop controls, pause reasons and missing-file/video recovery actions.
- Settings access from the playback panel, reset confirmation and diagnostic export errors.
- Tests added for real UserDefaults persistence, invalid saved values and preserving unrelated preferences on reset.
- 0.37 passed all 17 tests, including native Metal initialization, in GitHub Actions.
- 0.38 is local: Swift compilation, preference tests and manual UI/accessibility checks are pending.

## New in this batch

- Direct bundled-artwork application, playlists, menu bar and restoration.
- Persistent Done button and actual pixel-dimension notice.
- Beta Metal fog/ember compositing, speed, Fill/Fit, effect persistence and power policies.
- Developer ID helper and TestFlight feasibility guide in Packaging/DISTRIBUTION.md.
- Scene tests verify persistence, bundled resolution and Metal initialization when a GPU is available.

The Metal prototype supplies atmospheric effects, not a full scene layer editor. Physical Mac visual/performance testing remains required.

## Implemented locally

- Responsive gallery details: bounded media, narrow-window sheet, stacked display controls.
- Responsive Studio: no duplicate gallery inspector, compact media picker, readable long filenames.
- Accurate Fill/Fit preview using selected display aspect ratio.
- Loop edits refresh already applied wallpapers.
- Empty and unreadable media rejected before import; invalid dimensions and duration rejected.
- Inactive previews pause; gallery cards animate only the current preview.
- Sleep and thermal pause policies with wake display reconciliation.
- Removed disconnected assignments correctly; Maximum quality clears prior resolution limits.
- Asynchronous poster extraction with export progress.

## Validation status

- Catalog, bundled PNG decoding, plist parsing and version consistency: locally executable checks.
- Swift tests and ARM64 compilation: pending approved macOS Actions run; no Swift/Xcode toolchain in this workspace.
- 64 pause-condition combinations and invalid-media regression tests added, not yet executed.
- Window resizing, pointer input, sleep/wake and external-display behavior: pending physical Mac acceptance testing in QA_CHECKLIST.md.

## Production dependencies

- Apple Developer membership and distribution signing/notarization.
- Sandbox feasibility and App Store Connect setup if TestFlight is selected.
- Production update hosting and signed update delivery.
- Finished high-resolution wallpaper masters and animation assets; current bundled artwork remains concept previews.
- A full scene layer editor, advanced Metal effects and creator publishing remain future development.

This candidate is not yet a production release. No claim of complete UI or hardware testing is made.
