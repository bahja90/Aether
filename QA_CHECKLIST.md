# Aether release candidate QA checklist

Use this for every release candidate (see [Docs/RELEASE_PROCESS.md](Docs/RELEASE_PROCESS.md)).
The checklist that covered 0.41–0.53 is kept in [Docs/history](Docs/history/QA_CHECKLIST-0.41-0.53.md).

**Tier:** **S** = smoke, every candidate (about 20 minutes). **F** = full, the final candidate
before submission (about 90 minutes, split between Claude on the Mac and the owner).
**How:** **A** = automated today (`Packaging/preflight.sh` / `swift test`), **P** = automated
test planned for 0.65 ([update-safety plan](Docs/plans/update-safety.md)), **M** = by hand.

Record results in the candidate's GitHub issue as a copy of the [results table](#results).
Stop testing and report at once on a P0 (crash, data loss, purchase broken, review risk).

## 0. Automated gate (Claude, before handover)

| ID | Tier | How | Check |
| --- | --- | --- | --- |
| A1 | S | A | `bash Packaging/preflight.sh --install-check` passes: versions agree, App Store compliance, all unit tests, App Store target compiles in Release, launch smoke and memory, installed copy and widget registrations |
| A2 | S | A | Test count is not lower than the last release's (record it) |
| A3 | F | M | Help → Measure Performance on the Release build: under 500 MB with the window, under 250 MB wallpaper only, 95% of frames on time; compare with the last release |
| A4 | S | M | Help → Measure Performance, scrolling part: scroll Discover for at least 10 s; the report says "no hitch: met" at the display's refresh rate (60 Hz on the MacBook Air; 120 Hz needs a ProMotion display) (#49) |

## 1. Install and update

The update rows matter most: they are what every existing user goes through.

| ID | Tier | How | Steps → expected |
| --- | --- | --- | --- |
| U1 | F | M | **Fresh install** on a separate macOS user account with no Aether data: onboarding appears, skip works, Discover loads, download + Apply a wallpaper works, the widget gallery lists Aether in 3 sizes |
| U2 | S | M | **Update over the previous build** (install the candidate over the last one, with wallpapers applied, a playlist running and widgets on the desktop): first launch shows What's New once, wallpapers, playlists, favourites, clock and effects are unchanged |
| U3 | F | M | **Update from the App Store version through TestFlight** (the real user path): same expectations as U2, plus the purchase is still recognised (no watermark), launch at login is still on |
| U4 | S | P | After any update, **widgets show the current wallpaper** within a few seconds of the app's first launch, not the grey placeholder, in small, medium and large |
| U5 | S | P | After an update, **launch at login** is still registered (System Settings → General → Login Items) and starts Aether after logging out and in |
| U6 | F | P | Saved data from the previous App Store version (library, playlists, display assignments, settings, shared widget data) loads without loss (migration test with a saved fixture) |
| U7 | F | M | Only one Aether copy is registered (`--install-check` row of A1). On the owner's Mac, old Xcode copies are cleaned out before testing so results match a user's Mac |
| U8 | S | A | Update paths and the 0.64.15 saved-data fixture pass in `swift test` (`Release065Tests`): fresh install, same version, update, failed step retried |
| U9 | S | M | First launch after installing the candidate over the previous build shows no keychain password prompt, and downloaded wallpapers still open (#37) |

## 2. Launch and window

| ID | Tier | How | Steps → expected |
| --- | --- | --- | --- |
| W1 | S | M | Log out and in with launch at login on: wallpapers, menu-bar icon, playlists and widget start without a window |
| W2 | S | A/M | After W1, click the Dock icon: the main window opens (unit test for the window check exists; the Dock click is by hand) |
| W3 | S | M | Close the window with ⌘W and with the red button, then click the Dock icon: it comes back without resetting playback |
| W4 | F | M | Same with the menu-bar icon hidden, with Settings open, and with the window minimised |
| W5 | F | M | Quit and relaunch; force-quit once and relaunch: everything restores |
| W6 | F | M | Resize the window to its smallest and to full screen: no clipped controls on Discover, details, Studio, Playlists, Settings |
| W7 | F | A/M | MacBook with System Settings → Displays → Larger Text, Dock visible: the main window, Settings and every sheet fit above the Dock, buttons included (`MacBookScreenTests`, `capture-layouts.py`) |

## 3. Widgets

| ID | Tier | How | Steps → expected |
| --- | --- | --- | --- |
| G1 | S | P | Small, medium and large: picture, title and buttons fit inside the widget (no "etaway"/"ume" cut-offs), with short and very long titles |
| G2 | S | M | Next changes the wallpaper; Pause/Resume toggles and the label follows |
| G3 | F | M | Change the wallpaper in the app: every widget updates within a few seconds |
| G4 | F | M | Widget style "Automatic" with an app in front (dimmed widgets), on every display: picture and text stay, never a blank grey card |
| G5 | F | P | No wallpaper applied (fresh install): the widget shows a real "Open Aether" state, never the grey placeholder |
| G6 | F | M | After sleep/wake and after a restart, widgets still show the current wallpaper |
| G7 | F | M | Press Next in a widget or the app: the widget's title and picture change together with the desktop (#48, 0.65.4) |
| G8 | F | M | With two displays, press Next (menu bar, shortcut, widget) 10 times through stills, large pictures and videos: every screen changes in the same moment, well under a second, never one screen first or only one |

## 4. Displays, sleep and power

| ID | Tier | How | Steps → expected |
| --- | --- | --- | --- |
| D1 | S | M | Built-in display: still and video wallpaper apply, effects and clock draw |
| D2 | F | M | Two displays: different wallpapers on each; span across both; copy one to the other |
| D3 | F | M | Unplug and replug the external display while playing, and with an external display close and open the laptop lid: the right wallpaper returns on every screen, no stale window (no second wallpaper in a corner), and the status counts only connected displays |
| D4 | S | M | Sleep the Mac for at least a minute, wake it: wallpapers, clock and widget resume; clock shows the right time |
| D5 | F | M | On battery and in Low Power Mode, video pauses; plugged in, it resumes; manual pause stays paused |
| D6 | F | M | Full-screen app on one display pauses only that display; Spaces and Mission Control show the wallpaper |
| D7 | F | M | Lock screen and macOS screen saver show the chosen wallpaper / screen saver, with the watermark unless removed |
| D8 | F | A/M | Reduce Motion stops animation and transitions (policy tests exist; on-screen check by hand) |

## 5. Main features

| ID | Tier | How | Steps → expected |
| --- | --- | --- | --- |
| F1 | S | M | Discover: carousel, collections and the Browse All Wallpapers card at the end (no grid of every wallpaper under the rows); typing in search on Discover opens All Wallpapers with the search; download, Try and Undo, Apply |
| F1b | S | M | All Wallpapers (Discover → All chip or Browse All card): filters (type, colour, mood, size, Artist), search, sort; scrolling to the end keeps adding cards without a pause; arrow keys past the last card load more; In Motion's See All opens it with Animated on; going back to Featured clears the search and filters |
| F2 | F | M | Library: import a picture and a video (picker and drag), rename, favourite, delete (original file untouched), Free Up Space |
| F3 | F | M | Studio: effects, clock, painted effect areas, Share as a Scene, open the Scene again |
| F4 | F | M | Playlists: create, reorder, shuffle, time of day; picking a wallpaper by hand pauses the playlist and Resume works |
| F5 | F | M | Screen Saver page: a different screen saver per display |
| F6 | F | M | Settings: every page opens; backup and restore; iCloud sync on and off (favourites and playlists only) |
| F7 | F | M | Help → Report a Problem and Measure Performance produce text to copy; nothing is sent without the user |
| F8 | F | M | File → Import Wallpaper Folder… imports a folder of wallpapers and videos placed straight in it; no third-party product is named anywhere in the app (#44) |
| F9 | F | M | Settings → Playback → Sound for Effects → Sound on This Mac: macOS asks once; with Sound Visualizer on a wallpaper the bars follow music from any app, on speakers and on headphones, and stop within seconds when Aether pauses or the wallpaper has no sound effect. Refusing shows how to allow it |
| F10 | F | M | Click the empty desktop on each display: water rings on stills with effects and on videos; none for clicks on windows, icons in the Dock or the menu bar; the switch in Effects turns them off |
| F11 | F | M | Effects → Colors: every look and slider changes the wallpaper at once, still and video, without a jump at the loop; desktop picture, screen saver and card follow; Back to the Original Colors undoes it |
| F12 | F | M | Playlists → Rules for Apps: pause and show (wallpaper, setup), while open and only in front; afterwards the wallpaper from before returns, also after a force-quit; a wallpaper chosen during a rule stays |
| F13 | F | M | Playlists → Saved Setups: save with two displays, change both, bring it back from the page and from the menu bar |

## 6. Purchase (check only, never change products or prices)

| ID | Tier | How | Steps → expected |
| --- | --- | --- | --- |
| P1 | F | M | In TestFlight / sandbox: "Support This Art" shows its price, buying removes the watermark, Restore Purchases restores it on a second account install |
| P2 | F | M | Cancel and pending purchases leave the watermark and show a clear message |
| P3 | S | M | With the purchase owned, quit and reopen Aether: the macOS desktop picture (lock screen) is the clean copy, not the `-w` watermarked one (#40) |

## 7. Accessibility and languages

| ID | Tier | How | Steps → expected |
| --- | --- | --- | --- |
| L1 | F | M | VoiceOver: Discover → card → Apply → Settings can be done without the pointer; keyboard navigation works |
| L2 | F | M | Light, Dark, Increase Contrast, larger text: readable everywhere |
| L3 | F | A/M | German (longest text) and Arabic (right to left): no clipped labels; translation completeness test passes |
| L4 | F | M | With Arabic as the Mac's or Aether's language, the main window, Settings and Report a Problem mirror (sidebar on the right, text right-aligned) (#42) |

## 8. App Store review compliance

| ID | Tier | How | Check |
| --- | --- | --- | --- |
| R1 | S | A | `appstore-compliance-check.py` passes: no environment switches, update feeds, code loading or swizzling in App Store code; APPSTORE condition set |
| R2 | F | M | Every feature in What's New and the App Review notes can be reached from the visible interface; no hidden menus, gestures or remote switches; no "beta", "test" or "debug" wording |
| R3 | F | M | App Review notes, screenshots, What's New and the App Store version field describe this version and build |
| R4 | F | M | Privacy answers match `PrivacyInfo.xcprivacy` and what the app sends (ratings, anonymous usage when on, download counts) |
| R5 | F | M | The in-app purchase is visible and reviewable in this build; nothing changes payments |
| R7 | F | M | The widget extension's entitlements match the app's (app group, sandbox, application identifier): `codesign -d --entitlements - "…/AetherWidgets.appex"` on the archived build |
| R8 | F | A | `preflight.sh --install-check` signing report: the app and widget show the same team and app group (#46) |
| R9 | F | M | The privacy policy opens from the welcome, Settings → General, Settings → About and Help. The welcome shows Count my downloads for artists; the switch is off until it is turned on; with Skip, or with the switch off, a download sends nothing to `/api/downloads` |
| R10 | F | M | The sound permission text matches the feature, the review notes describe sound, desktop clicks, colors, app rules and setups, and nothing listens before the switch is on |
| R6 | F | M | Content: catalog wallpapers' names and rights notes are as the owner approved (see the rights register) |

## 9. Security ([rules](Docs/SECURITY.md))

| ID | Tier | How | Steps → expected |
| --- | --- | --- | --- |
| S1 | S | A | `security-check.py` and `Release0656Tests` pass (part of A1) |
| S2 | F | M | Without the purchase, import a copy of a downloaded Aether wallpaper: the Aether wallpaper opens with a note, nothing is imported, and the desktop shows the watermark |
| S3 | F | M | In the sandbox, buy Support This Art, then refund it: the watermark returns on the desktop and on the lock screen without a restart (at the latest after 6 hours) |
| S4 | F | M | Import your own JPEG, PNG, HEIC, a phone video and a Scene you exported: all still work, without a watermark |
| S5 | F | M | Back up, restore, reopen: favourites, playlists and effects return; usage sharing, iCloud sync and launch at login stay as they were on this Mac |
| S6 | F | M | Without the purchase, download a still and a video: one watermark on every display (built-in, external, portrait), sharp and not doubled; also with effects, on the screen saver and on the lock screen |
| S7 | F | M | In the sandbox, buy Support This Art with three Aether wallpapers downloaded: the ones on the displays lose the watermark first, the others follow, and crop, speed and playlist stay |
| S8 | F | M | Buy while offline: the picture keeps its watermark, the purchase section says why, and it disappears by itself after going online |
| S9 | F | M | Refund the sandbox purchase: the watermark returns at once, the marked copies come back, and the server refuses a new download |
| S10 | U | M | Update from 0.65.6 with downloaded wallpapers, before and after the catalog is switched over: nothing disappears from the library |
| S11 | F | M | Without the purchase, set every slider to both ends on a still and a video: the watermark keeps its own colors on the desktop, the screen saver and the lock screen |

## Results

Copy into the candidate's issue:

```
Candidate: 0.xx.x (build) · commit · tested by · date · Mac model · macOS
Preflight: pass/fail · tests: N passed
| ID | Result (pass / fail / skipped) | Notes or issue # |
| U2 | | |
…
Findings (all at once): severity · steps · expected · actual
```
