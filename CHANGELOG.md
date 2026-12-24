# 0.67.0 (90) — What the best wallpaper apps have and Aether missed

The owner, on 24 December 2026: "look online for the best wallpaper engine app, see what we are missing and add it".

- **Effects move with the Mac's sound:** Settings → Playback → Sound for Effects has two sources. New: the sound this Mac plays (macOS 14.2 or later, `SystemAudioTap`, a private Core Audio tap). It is off until turned on, macOS asks for permission, and Aether listens only while a wallpaper with a sound effect is playing on a display. As with the microphone, the sound becomes a loudness and eight levels and is dropped at once.
- **Water rings:** a click on the empty desktop sends rings across wallpapers with effects, still or video. A switch in the Effects tab turns them off; people who had turned the cursor trail off start with them off. Clicks on windows, the Dock and the menu bar do nothing. Only window positions are read, and no permission is needed.
- **Colors per wallpaper:** 11 one-click looks and five sliders (brightness, contrast, saturation, warmth, hue) in the Effects tab, on stills and videos. The macOS desktop picture, the screen saver and the previews follow. The file is never changed, and the watermark is drawn over the finished colors.
- **Rules for apps** (Playlists page): while an app is open, or only while it is in front, Aether pauses, or shows a wallpaper or a saved setup. Afterwards the wallpapers from before come back, also after a crash. A wallpaper the person chooses themselves stays.
- **Saved setups** (Playlists page and menu bar): what every display shows, with crop and speed, saved under a name.
- **Every MacBook screen:** the window, Settings and all sheets fit also with Larger Text; before, buttons could be below the edge of the screen. A long video name no longer pushes the switches out of Settings.
- **Fixed:** the light that follows the pointer didn't show over videos (since 0.61).
- Backups contain colors, rules and setups; they never turn listening on. New strings in all six languages. ADR 0019, security rules, QA rows F9 to F13, S11 and R10, `Release067Tests`.

# 0.66.1 (89) — Release candidate 2 of 0.66: ready for the new developer account

The owner, on 23 December 2026: "do any tests or polishments that are required, to make the app ready to be submitted in my new Apple developer account".

- **Download count asks first:** Aether tells its server which wallpaper finished downloading (for artists' counts) only when Count my downloads for artists is on. The welcome's last page shows the switch, off until the person turns it on, and Settings → General → Community and Privacy has it too. Before, it was sent for everyone and could not be turned off, which App Review guideline 5.1.1(ii) doesn't allow.
- **Privacy policy in the app:** linked in the welcome, Settings → General, Settings → About and the Help menu (guideline 5.1.1(i)). Before, no screen linked to it.
- **First launch without a connection to the catalog:** the catalog inside the app is today's. The one in 0.66.0 still named the public originals that were deleted on 23 December, so a download before the first catalog check failed.
- **New account:** `Packaging/app-identity.py` changes the bundle ID, team, app group, widget ID and purchase ID together and checks that they agree (preflight and pull requests). Apple doesn't let the new account use the old bundle ID; see `Docs/NEW_ACCOUNT.md` and ADR 0018. The IDs in this build are still the old ones.
- **Welcome:** the sentences about the watermark and the purchase are no longer cut off on the last page.
- **App Store screenshots:** `Packaging/capture-layouts.py` takes seven current ones at 2880 × 1800, with Aether's own art only.
- New strings in all six languages. `Release0661Tests`, QA row R9.

# 0.66.0 (88) — Release candidate 1 of 0.66: clean wallpapers only for supporters

The owner approved the plan "Aether: clean wallpapers only for supporters" on 23 December 2026, after the security check of 0.65.6 showed that the originals were public files with the watermark drawn on top by the app.

- **Two versions of a wallpaper:** a catalog entry can have `remoteAsset.clean` (checksum, size, file type). Then the public file has the watermark inside the picture, and the original is private. Entries without it work as before, so 0.66 runs with today's catalog and with the new one.
- **Supporters** get the original from `aetherart.app/api/clean/…` (`CleanFileService`): the app sends the purchase Apple signed, the website checks it and answers with a pass for one hour. Downloads continue where they stopped and are checked by size and SHA-256.
- **After buying, restoring or a refund** (`WallpaperLibrary.matchCopies`) every downloaded Aether wallpaper is replaced by the right version, the ones on a display first; wallpaper, crop, speed and playlists stay. If the server can't be reached the marked copy stays and Aether tries again after 30 seconds, 2, 10 and 30 minutes; a refusal is tried again with the next catalog check. The purchase section says which of these is happening.
- **The app still draws the watermark** on every wallpaper that isn't paid for. Where the mark inside the picture is completely visible the drawn one lies exactly over it, so there is one mark; where a crop, a portrait or ultrawide display or the Dock hides it, the drawn one stands in the corner as before.
- **Existing downloads** stay on the Mac when the catalog changes. They count as originals: supporters keep them, for everyone else they are replaced by the marked copy.
- Copies of both versions are recognised when imported.
- `Packaging/mark-wallpaper.swift` makes the marked copy of a video (or of a picture a browser can't open) on a Mac.
- Privacy manifest: Purchase History for app functionality. Privacy text in Settings and next to the purchase button. New strings in all six languages.
- ADR 0017, security rules, QA rows S6 to S10, `Release066Tests`.
- The tests no longer add to the public download count of a wallpaper.

# 0.65.6 (87) — Release candidate 7 of 0.65: security check

The owner, on 23 December 2026: "check the whole app and website for bugs, also make sure its safe against attacks, users cannt cheat around the support this art … also any development should follow this practice."

**Support This Art**

- **Copies of Aether wallpapers:** importing an exact copy of a catalog file (also through a link or inside a Scene) opens the catalog wallpaper instead of making a personal import without the watermark. Copies already in the library get their watermark after launch and after each catalog check; the file is not changed (`CatalogArtMatcher`). They can still be moved to the Trash.
- **Purchases:** only a purchase Apple signed for this app counts; purchases from Xcode's StoreKit test no longer do. The purchase is read again every 6 hours, and after a refund the lock-screen picture gets its watermark back (before, only the desktop did).
- **Desktop copy:** when the watermark can't be drawn, no copy is made (before, an unmarked one was).

**Files from other people**

- **Pictures and videos (`UntrustedMedia`):** pictures are recognised by content, limited to common formats and 300 megapixels, and checked before decoding; videos can't load other files or web addresses. Camera raw, Photoshop, PDF and SVG files are refused as pictures.
- **Scenes:** a prepared Scene could crash Aether (sizes that overflow when added) or replace its picture after the checksum (two files with one name). Both are refused. Artist links must be plain public https addresses.
- **Backups (bug):** restoring a backup rewound Aether's upgrade steps and could switch on usage sharing, iCloud sync and launch at login. These now stay as they are on this Mac. Files over 32 MB are refused.
- Playlists and schedules from a backup or iCloud are bounded; `project.json` is only read when small; titles and slider names are shown as plain text.
- The unused hook that could start an external video converter is gone.

**Network and build**

- Ratings, reports and counts use a session without cookies that follows redirects only on aetherart.app.
- GitHub workflows use actions pinned to exact commits and keep no credentials.
- New `Docs/SECURITY.md`, `Packaging/security-check.py` (preflight and pull requests), ADR 0016, QA rows S1–S5, `Release0656Tests`. New strings translated into all six languages.

# 0.65.5 (86) — Release candidate 6 of 0.65: Discover without the list of every wallpaper

The owner, on 0.65.4: "I don't think we need that section, the all wallpapers … in the future we might have thousands or … hundreds of thousands of wallpapers. That will slow down the app."

- **Discover is a front page:** the All Wallpapers grid under Discover's rows is gone. Discover shows the featured carousel, its curated rows (Scenes, Top Rated, In Motion, the season, New This Week / Just Added) and a **Browse All Wallpapers** card at the end.
- **All Wallpapers page:** a new page under Discover (the "All" chip; the first chip is now "Featured" for Discover itself) with search, sort and the type, colour, mood, size and Artist filters. Typing a search on Discover opens it with the search; In Motion's See All opens it with Animated on. Going back to Featured clears the search and filters.
- **Loads page by page:** every wallpaper grid (All Wallpapers, categories, Community, Library and the rest) now draws 60 cards and adds the next 60 when you scroll within two rows of the end (`GalleryPaging`), instead of handing the grid every wallpaper at once.
- Note: the catalog itself is still one `catalog.json` file, capped at 1,000 wallpapers and 2 MB. Going far past that needs a paged catalog from the server (a separate piece of work on the website and R2).
- New strings translated into all six languages. New `Release0655Tests`; QA rows F1 and F1b.

# 0.65.4 (85) — Release candidate 5 of 0.65: Next is instant, on every screen and the widget

The owner, on 0.65.3 (84) with two displays: "sometimes, not all the time, there is a delay when I click on next", up to 4 seconds on some wallpapers, and "once the user press on next, the wallpaper on the widget itself and the wallpaper on whatever screens … they should change simultaneously." Three causes, all fixed:

- **Next changed one screen:** without a playlist set to a display, Next applied the next wallpaper to the first display that showed one; the other screens kept theirs. Next (and Previous) now change every connected display that shows a wallpaper, each moving on from its own wallpaper (screens showing the same one stay the same); a playlist set to one display still changes only that display, and a panorama (Span Across Displays) stays a panorama.
- **Waiting for the decode:** the change decoded the picture on the main thread during Next (a 5504×3072 catalog still, or a 6K picture), and a video waited for its decoder's first frame, which on a cold decoder can take seconds. What Next would show on each display is now decoded ahead of time, in the background (`PreparedWallpapers`): a still at the size its display needs, a video as the exact frame it starts on, shown until the video draws. At most four pictures are kept (one per display), a few tens of MB.
- **Screens and widget out of step:** each display changed as soon as it was ready. Changes made by Next now wait for each other (`WallpaperEngine.together`, at most 1.5 s for a display that is not ready) and appear in the same run-loop turn, and the widget is told once, afterwards. The widget's picture for the next wallpaper is made ahead of time and put in place before the title (one reload instead of two, #48), written whole (never half a file), and the widget's Next and Pause buttons wait up to 1.5 s for Aether's update before returning, so WidgetKit redraws the widget with the new wallpaper.
- Measured on the owner's Mac (built-in display and the 27-inch M27QA, debug build, 6016×6016 HEIC pictures and 4K HEVC videos): both screens started their crossfade in the same 5 ms poll, 138–157 ms after Next, for two videos, two 6K pictures and a mix. Before, Next changed only the built-in display.
- The widget's display count uses connected displays only, like the rest of the app.
- New `Release0654Tests`.

# 0.65.3 (84) — Release candidate 4 of 0.65: two displays, lid closing, widgets with an app in front

Claude tested 0.65.2 (83) from TestFlight on the owner's Mac on 19 December 2026 with two displays: the built-in screen (2940×1912, 60 Hz) and a 27-inch M27QA (2560×1440, 180 Hz over Thunderbolt). Different wallpapers per display, the same video on both, Span Across Displays, a screen saver per display and Measure Performance at 180 Hz (370 MB with the window, 223 MB wallpaper only, 97.3% of frames on time, about 4% processor with video on both screens) passed. Four bugs were found and are fixed here:

- **Lid closing and opening (P1):** `DisplayManager.$displays` publishes before the new list is stored, and the engine reconciled its wallpaper windows from `displays`, so every reconcile used the screens from before the change. Closing the lid left the laptop's wallpaper window open; macOS moved it into the external screen's bottom-left corner, on top of that screen's wallpaper. Opening the lid then removed the laptop's window and made none, so the laptop showed only the still copy without the live wallpaper or clock. `DisplayManager.displaysChanged` now fires after the list is stored and `AppServices` reconciles from it. Unplugging and replugging an external display took the same path.
- **Blank widgets with an app in front (P1):** while an app is in front, macOS draws desktop widgets in its dimmed style. The wallpaper was drawn as content (0.64 moved it out of the removable background, which macOS dropped), and in that style a plain picture is tinted into one solid shape that also hid the white text: small, medium and large widgets showed a grey card on both displays while Calendar and Weather drew normally. The picture is the widget's background again, marked `containerBackgroundRemovable(false)`, and on macOS 15 and later it is media art kept in full colour (`widgetAccentedRenderingMode(.fullColor)`).
- **"Running on 3 displays" with two screens (P3):** the sidebar status, the menu-bar status and Measure Performance counted every saved display assignment, including those of displays that are not connected (kept so their wallpaper comes back). They now count the connected displays only (`WallpaperEngine.connectedAssignments(on:)`).
- **Picker tiles and VoiceOver (P3):** the wallpaper tiles in the screen saver and playlist pickers replaced the button's accessibility children, which also dropped its press action, so VoiceOver could not choose a wallpaper there. The tile has the action again.
- QA checklist: D3 also covers closing and opening the lid with an external display, and G4 checks the widget's picture and text with an app in front on every display.
- New `Release0653Tests`.

# 0.65.2 (83) — Release candidate 3 of 0.65: fan art labelled openly, download count stated

On 11 December 2026 App Review rejected 0.64.15 (79) and the 0.65.0 (81) beta again under guideline 5.6 ("features that appear to have been intentionally hidden during the review process"), without naming a feature. An audit found no hidden code, but three things Apple could read as concealment. The owner chose to keep the game art and say so openly.

- **Fan art labelled:** the 26 catalog wallpapers of GTA VI, Elden Ring and Phantom Blade Zero carry a new optional catalog key `fanArt` (`work`, `owner`; older versions ignore it). Details shows "Fan art" in its summary line and the sentence "Unofficial fan art of <work>. Not made, approved or endorsed by <owner>." (owners: Rockstar Games; FromSoftware and Bandai Namco; S-GAME), and each is tagged "Fan art". The six Elden Ring titles renamed on 16 November 2026 to neutral names name their characters again (Content/TITLE_RENAMES.md). Both catalog copies stay identical.
- **Download count stated:** since 0.64.10 every finished catalog download sends the wallpaper's ID (nothing else) to aetherart.app for artists' counts, with or without usage sharing. Settings → About → Privacy now says so in all seven languages; the App Store Connect review notes and privacy answers must say so too.
- **Check:** `Packaging/appstore-compliance-check.py` fails when catalog art whose collection, tags or file name names a known game has no `fanArt` notice, or when the two catalog copies differ (52 errors on 0.65.1's catalog, 0 now).
- The live catalog on R2 must be published with the same entries for the labels to show in installed apps (needs the owner's go-ahead).
- New `Release0652Tests`.

# 0.65.1 (82) — Release candidate 2 of 0.65: fixes from Claude's QA pass of 0.65.0

Claude tested 0.65.0 (81) from TestFlight on the owner's Mac on 10 December 2026, installed over 0.64.16: the update kept the downloads and settings, Aether started at login after a restart, the widget was refreshed 4 seconds after launch, there was no keychain prompt, and with only the wallpaper running Aether used 178 MB on average (target under 250 MB met). Arabic mirrors the main window and Settings. Two problems found, both fixed here:

- **Wallpaper check retried after a login launch:** when Aether starts at login before Wi-Fi is up, the check for new wallpapers failed and Discover said "Can't check for new wallpapers right now" for up to 6 hours. A failed check is now tried again after 30 seconds, 2 minutes, 10 minutes, then every 30 minutes.
- **Translated pause reasons:** the playback status said, for example, "Paused for battery power" in English inside the Arabic, German and other translations. The reasons (battery power, Low Power Mode, display sleep and the others) are now translated in all six languages.
- Not measured yet: scrolling with a real trackpad (the 0.65.0 window-open figures, 471 MB and 80.7% of frames on time, came from accessibility scroll jumps, not trackpad scrolling).

# 0.65.0 (81) — Release candidate: updates that look after themselves, smoother scrolling, Arabic right to left

The 0.65 release cycle on `develop` (milestone "0.65", scope approved by the owner on 10 December 2026). Built in one batch from the [update safety plan](Docs/plans/update-safety.md) and the findings of the 0.64.15 QA pass (issue #39). Preflight on the owner's Mac passed on 10 December 2026 (288 tests, App Store target Release build, smoke test), after one round of fixes found by the first run (a constant the test could not see, the missing "Drifting Fog" translation, a scrolling test fixture shorter than the 10 s the report judges); the only failed row is the install check, because 0.64.16 is still installed.

- **Update check on every launch (`UpdateCoordinator`):** Aether records the version and build it last ran and, after an update, runs numbered upgrade steps for saved data in order, once each. A step that fails is recorded and tried again next launch instead of being skipped or blocking launch; a fresh install runs no steps. Saved data written by 0.64.15 is kept as a synthetic test copy in `Tests/Fixtures/0.64.15/` (no real user data) and must keep loading. Every place Aether saves data is listed in [Docs/modules/saved-data.md](Docs/modules/saved-data.md).
- **Widgets can't stay stale:** the app refreshes every widget at launch, widget timelines ask macOS to come back after 30 minutes, and the shared widget data carries a schema version; data the widget doesn't understand shows a real "Open Aether" state instead of the grey placeholder. Next updates the widget's title at once and its picture right after, from the card picture already on disk (#48).
- **Launch at login stays on:** the choice is remembered separately from macOS's registration. After an update, if you wanted it and macOS dropped it, Aether registers again; if macOS needs your approval, Settings → General says so with an Open Login Items… button. It is never switched on for someone who didn't ask.
- **No keychain prompt at launch (#37):** the key for downloaded wallpapers moved to the data-protection keychain (the old copy is migrated once, never deleted, never replaced by a new key) and is read only when a downloaded wallpaper is first opened, off the main thread.
- **Isolated smoke test (#38):** SwiftPM test and smoke runs use their own data folder and an in-memory key, so they never touch the owner's library or keychain.
- **Smoother scrolling (#49):** hovering a card no longer redraws the whole gallery (the previewed wallpaper has its own small object), the filtered list is worked out once per change instead of on every redraw, and download progress updates on whole percents. Help → Measure Performance now records scrolling separately: seconds scrolled, the display's refresh rate, frames on time and hitches (the target is no hitch). The owner's MacBook Air has a 60 Hz display, so 120 Hz can only be checked on a ProMotion display (UNVERIFIED).
- **Arabic right to left (#42):** with Arabic chosen, every window mirrors. Missing translations added in all six languages (theme, fill and fit, intervals, Day/Night, login items); German says Playlist instead of Wiedergabeliste.
- **Import Wallpaper Folder… (#44):** the folder import has neutral wording and names no other product, at the owner's choice. It also imports videos placed straight in the chosen folder.
- **Less memory (#43):** still wallpapers are kept as one decoded bitmap instead of being decoded again for every frame, depth maps are capped at 2048 pixels, and small desktop pictures are decoded once.
- **Widget signing check (#46):** `Packaging/preflight.sh --install-check` reports the app's and the widget's signing (application identifier, team, app group, embedded profile), so a mismatch is seen before upload.
- **Polish from the walkthrough (#45):** your own imports say "Your import" (the Artist row says "You") instead of an empty name; the window reopens on the last page used in this session; sidebar labels shrink instead of being cut; window tabs are off; playlist tiles have Move Earlier / Move Later; "Next change at" shows a time; the Apply button has a display icon; names are left out of problem reports.
- **What's New** lists the 0.65 highlights.
- New `Release065Tests`; Linux checks: App Store compliance 0 errors, release metadata consistent.

# 0.64.16 (80) — Release candidate 2: supporters' lock screen without the watermark, private Scenes

The first full QA pass under the new [release process](Docs/RELEASE_PROCESS.md) (0.64.15 (79) as release candidate 1, results in issue #39) found two release blockers. 0.64.16 fixes only those; the other findings are in the 0.65 milestone. Preflight on the owner's Mac passed (249 tests) and it was uploaded to App Store Connect on 9 December 2026 (not submitted).

- **Lock screen without the watermark for supporters (#40):** after every launch the macOS desktop picture (lock and login screens, macOS's screen saver, the desktop after quitting) went back to the watermarked copy for people who bought Support This Art. The purchase arrives after launch restores the wallpapers, and the refresh it triggers read the purchase state before it had changed. The new state is now passed along.
- **Nothing personal in shared Scenes (#41):** Share as a Scene no longer includes the clock greeting name or the original file name; the picture or video is stored as `media.<ext>`.
- **Tests and tooling:** a playback test no longer changes the Mac's real desktop picture; `Packaging/preflight.sh` unregisters its own build from Launch Services and fails on extra registered copies.

# 0.64.15 (79) — App Store build without hidden code paths (App Review guideline 5.6)

On 7 December 2026 Apple rejected App Store version 0.54 (46) and every TestFlight build from 0.55 (47) to 0.64.13 (77) under guideline 5.6, Developer Code of Conduct: "the app contains features that appear to have been intentionally hidden during the review process". Apple did not name the features. 0.64.15 is 0.64.14 with every code path removed from the App Store build that a reviewer could not reach. Built on the owner's Mac on 9 December 2026: all 249 tests pass, Release archive OK, uploaded to App Store Connect.

- **No in-app updater:** `UpdateService`/`UpdateManifest` (an update-feed client for direct downloads, unreachable since its Settings entry was removed in 0.64), `Packaging/sign-update-manifest.py`, `update-manifest.example.json` and the `AetherUpdateFeedURL` key are deleted. Aether updates only through the App Store.
- **No environment-switched modes in the App Store build:** the `AetherEngine` target now compiles with `APPSTORE`. It compiles out the layout and store-screenshot capture (`AETHER_LAYOUT_CAPTURE_DIRECTORY`, `AETHER_TEST_LIBRARY_PATH`, `AETHER_STORE_SCREENSHOTS`) and the launch smoke heartbeat (`AETHER_SMOKE_HEARTBEAT`). CI keeps them in the SwiftPM build, which is the only one it captures or smoke-tests.
- Removed the two update-manifest tests; docs updated (architecture, build module, release checklist, context audit).

# 0.64.14 (78) — The Dock icon opens Aether after a restart, tidy desktop widget

From the owner's report on 9 December 2026: after restarting the Mac, Aether started at login (wallpaper and widgets running) but clicking its Dock icon did nothing until Aether was force-quit and reopened; and the desktop widget's controls looked wrong (the title cut to "etaway", the Resume button to "ume", a play button half off the edge, "Paused" over the artwork). Not compiled on macOS yet (UNVERIFIED); `swift test` not run.

- **Dock icon after a login launch:** when Aether starts at login without a window, the Dock icon (and the menu-bar "Open Aether", File → Open Aether Window and Window → Aether) now open the main window. Before, the only way to make a window came from a window that had already been shown, so after a login launch there was nothing to open (`MainWindowCoordinator.setLaunchOpener`, set by the menu commands that SwiftUI builds at launch).
- **Widget fits its size:** the picture no longer sets the widget's layout size. A wide picture in the small and large widgets made the layout wider than the widget, so the title and buttons were cut at the left edge; in the medium widget it pushed "Paused" up onto the artwork. Now the title, Next and Pause/Resume sit inside the widget, the status sits in a small dark pill, the top and bottom are shaded for readable text and the large widget has full-size buttons.
- New `Release06414Tests`.

# 0.64.13 (77) — Lighter when the window is open, from Claude's full recheck of 0.64.11

Claude rechecked 0.64.11 on the owner's Mac (5 December 2026, Release build, 30 seconds each): idle processor use with the main window open went from 14% to 3.6% with these fixes, and all 246 tests passed (on top of 0.64.11, before 0.64.12 was added). 0.64.13 is 0.64.12 plus these fixes; not compiled on macOS as a whole yet (UNVERIFIED).

- **Background lights drift without app work:** the main window's two aurora lights are moved by Core Animation (`AuroraDriftLights`, `AuroraDriftView`) instead of a SwiftUI repeat-forever animation, which recomputed the window's layout every frame. Same look; with Reduce Motion, or where the background doesn't drift (sheets), the lights stay still.
- **No full-window redraw every 3 seconds:** `SystemStateMonitor` assigns its published power, thermal and full-screen values only when they change.
- **Edited pictures get new small copies:** `PreviewDiskCache.file` reads the original's size and date from the file system each time; `URL.resourceValues` cached them, so a picture edited while Aether ran kept its old preview.
- **VoiceOver opens details:** pressing a gallery card with VoiceOver selects it (shows details), or toggles it while picking several, instead of applying the wallpaper (not checked in the running app, UNVERIFIED).
- **Storage labels:** Settings → Storage says "Wallpapers on this Mac" (it counted downloads too, not only imports); Manage Storage shows Animated and Static translated. In all seven languages.

# 0.64.12 (76) — Entering a name ends with a confirmation

From the owner's test on 5 December 2026: after typing their name for the clock greeting, pressing Return or clicking outside the field gave no sign that the name was taken, and the cursor kept blinking as if the field was still waiting. The greeting on the wallpaper did show the name. Not compiled on macOS yet (UNVERIFIED); `swift test` not run.

- **Return or a click elsewhere finishes the name:** the greeting name (a wallpaper's Effects tab and Studio's clock designer) and Studio's artist name use a new `CommitTextField`. Return or a click elsewhere ends editing (the cursor stops blinking), trims the name to what is shown (30 characters for the greeting, `ClockSettings.greetingNameLimit`) and shows a check mark with "Name saved" (or "Name removed" when emptied, "Artist name saved" in Studio) for 2.5 seconds, also read out by VoiceOver. Escape puts back the last saved name. The greeting still changes on the wallpaper as you type.
- **Artist name kept on a click elsewhere:** Studio saved the artist name only on Return; clicking elsewhere now saves it too.
- **Clicking outside any text field ends its editing:** a click anywhere outside the field being edited (empty space, another control) ends the editing in that window, as in other Mac apps (`EndEditingOnOutsideClick`, installed at launch). Before, the cursor stayed in the field.
- Translations in all seven languages; new `Release06412Tests`.

# 0.64.11 (75) — Build fix for 0.64.10

From the owner's Xcode build of 0.64.10 on 5 December 2026: 3 errors in DiscoverView, "Cannot find 'actions' in scope". In 0.64.9 the gallery card's select, Quick Look and favorite closures were written as `actions.select()` and so on inside the code that builds `actions`, so they referred to nothing. They now call the library directly (`library.select(wallpaper)`, `library.quickLook = wallpaper`, `library.toggleFavorite(wallpaper)`), as the card did before 0.64.9. Not compiled on macOS yet (UNVERIFIED).

# 0.64.10 (74) — Download counts for artists, and their artist page

At the owner's request (5 December 2026): artists can follow their own work. The owner approved the plan (`Docs/plans/artist-dashboard.md`) and chose sign-in by emailed link and counting every download. The page itself is on Aether-Website `feature/0.64` (`artist.html`, migration `0006-artist-access.sql`, ADR 0003), not deployed. Not compiled on macOS yet (UNVERIFIED); `swift test` not run.

- **Every download counted for artists:** when an Aether wallpaper finishes downloading, the app sends the wallpaper's ID to `https://aetherart.app/api/downloads`, with no installation identifier and no cookies, for everyone. Before, downloads were counted only with "Share usage statistics" on (off by default). With sharing on, the usage record is still sent as before. Settings → About → Privacy says so in plain words.
- **Artist page:** Help → Your Art (for Artists)… and a "See Your Art" link on the Community page open `aetherart.app/artist.html`, where an artist signs in with an emailed link and sees each submission's status (with the reviewer's reason when not accepted, and withdraw while in review) and, per published wallpaper, downloads (all time, last 30 days, 12 weekly bars), people who kept it and ratings.
- Translations in all seven languages; new `Release06410Tests`.

# 0.64.9 (73) — Opens on Discover, Free Up Space shows what it did, quicker Library and scrolling

From the owner's test of 0.64.8 on 5 December 2026: the app opened on Playlists after installing a new build; Settings → Storage → Free Up Space gave no sign that anything happened; Library took about a second to appear; scrolling was still a little choppy. The owner confirmed the details panel scrolls with his trackpad. Not compiled on macOS yet (UNVERIFIED); `swift test` not run.

- **Always opens on Discover:** every launch, fresh install or not. The page last open is no longer saved or restored (the old saved value is removed at launch).
- **Free Up Space:** the Temporary Files card shows the space they use, the button shows "Freeing Up Space…" with a spinner, and then "Freed 84 MB" (or "Nothing to free") with a check mark. It now also empties the library card pictures (Caches/RemoteThumbnails) and the new small copies (below), not only the depth maps and the memory caches (`TemporaryFiles`).
- **Quicker Library:** pictures of the user's own wallpapers and video posters are kept as small copies in Caches/Aether/Previews at the size shown (`PreviewDiskCache`, at most 600, oldest removed at launch). Opening Library reads these small files instead of decoding every 5K original again; a copy is remade when the original changes. Cache folder only; no user data.
- **Smoother scrolling:** a gallery card now redraws only when what it shows changes (`WallpaperCardContent`, compared with `Equatable`). Before, any change in the library redrew every card at once: the start of each scroll (which stops the hover preview), hovering a card, and each download step. The start of a scroll and hovering also no longer send a change when nothing changed.
- Translations in all seven languages; new `Release0649Tests`.

# 0.64.8 (72) — Fixes from a full walkthrough of the app

Claude went through every page of 0.64.7 (71) on the owner's MacBook Air with computer use on 5 December 2026 (Discover with its filters, sort, search and details panel; Community; Library with Imports & Downloads, History and Studio; Playlists; Screen Saver; every Settings section; Help → What's New and Report a Problem). Confirmed working: cards no longer reload when scrolled back to (the 0.64.7 fix), the New Playlist sheet, Settings sections, What's New, the Report a Problem form. Not compiled on macOS yet (UNVERIFIED); `swift test` not run (the cloud workspace has no Swift).

- **Seasons and moods by whole words:** Winter Picks showed Vice City wallpapers ("ice" inside "Vice"), and Calm matched 30 of 49 wallpapers, fights included. Words now match whole (plurals count), with a few more words (icy, snowy, frozen, misty, leaf); "fall" is no longer an autumn word (Waterfall). Calm by colour needs a muted picture (saturation under 0.3), and battle, duel, chase, getaway, storm, fire and similar words rule Calm out (`DiscoveryWords`).
- **Filters you can see:** the Filters menu shows how many filters are on ("Filters (2)"); the Sort menu shows a check mark next to the current order; changing a filter keeps the filter bar at the top instead of landing somewhere unrelated; the empty result says to change the colour and Filters menus.
- **Community empty page:** says artists' wallpapers appear after review and offers Submit Your Art, instead of "No Wallpapers Found" with Import Wallpaper.
- **Faster small cards:** a downloaded Aether picture in a card (up to 480 points) uses the catalog's small picture, already cached, instead of decoding the full 5K file (about 3 s each on battery).
- **Details panel:** "Resolution" (which showed the display's size) is now "Your display"; the crop and effect sliders line up; "Edit Painted Area…" no longer breaks onto two lines; the old "Applied to …" line is gone; the artist link is violet; the Community box keeps Report a Problem on the left; report reasons and Send Report are translated.
- **Library History and Studio:** the title bar says History or Studio (it said "Aether Engine"), both pages have the large page title like the other pages, History rows use the glass style, and Studio's empty page has an Import Wallpaper… button.
- **One spelling:** the app's text is American English throughout (Color, Favorites, anonymized, Sound Visualizer, Color Pulse) with typographic apostrophes; saved effect settings keep their old names inside. Existing translations moved to the new wording.
- **Translated labels:** several labels built from a condition or a returned string were shown in English in every language (Set Up/Edit Time of Day, Pause/Resume, Exporting…, Select All/Deselect All, Support This Art and others). They are translated now, and four older lines were missing in French, Spanish, Turkish and Japanese.
- **No system blue:** links (artist, What's New release notes, licence) are violet; the Report a Problem window and the report sheet use violet for checkboxes and the email address.
- **Smaller things:** Support This Art reads the same in the sidebar and Settings; Settings → General says "Show Welcome Again" like the Help menu; the shortcut remove buttons are read as "Remove shortcut" by VoiceOver; the colour filter is read as "Color filter"; File → Open Aether Window (⌘N) and Window → Aether (⌘0) bring the main window back instead of making a second one; the About window shows a copyright line.
- Translations in all seven languages; new `Release0648Tests`.

# 0.64.7 (71) — Gallery pictures stay loaded, less memory after closing the window

Claude tested 0.64.6 (70) on the owner's MacBook Air with computer use (5 December 2026, Release build, on battery, still wallpaper paused). Measure Performance, full run: window open 569 MB average, 649 MB peak, 26% processor, 95.2% of frames on time (target met), longest pause 262 ms; wallpaper only 293 MB average, 347 MB peak, 1% processor. Scrolling Discover showed cards falling back to their colour placeholder when scrolled back to. Not compiled on macOS yet (UNVERIFIED).

- **Card pictures kept on disk:** `RemoteWallpaperCatalog.thumbnail` downloaded a library card's picture every time it was not in the small memory cache (it never kept the file). Pictures are now kept in Caches/RemoteThumbnails (SHA-256 file names, newest 400, at most 2 MB each; macOS may clear the folder and Aether downloads them again). New cache in the Caches folder only; no user data.
- **Decoded at the card's size:** a new 640 px step (`PreviewImageCache.pixelTiers`); a 282-point card on a Retina screen used 960 px pictures (about 2 MB each) and now uses 640 px (about 0.9 MB). The library card cache is 48 MB, enough for the whole gallery, and keyed by size.
- **No placeholder flash:** a card whose picture is already in memory draws it at once instead of showing the colour placeholder for a frame first (local and library cards).
- **Memory back to macOS:** after the window closes and the previews are freed, Aether asks macOS to take back the freed memory (`malloc_zone_pressure_relief`), so Activity Monitor shows the lower figure straight away.
- New `Release0647Tests`; `Release063Tests` updated for the 640 px step.

# 0.64.6 (70) — Build fix for 0.64.5

0.64.5 (69) did not build on the owner's Mac (5 December 2026, Xcode): rewriting `PerformanceCheck` for the guided check dropped `static let shared`, so `AetherApp` reported "Type 'PerformanceCheck' has no member 'shared'" and `PerformanceCheckView` "Failed to produce diagnostic for expression". `shared` is back; nothing else changed apart from removing a redundant `nonisolated` on `DesktopStandIn.cropped`. Everything listed under 0.64.5 is in this build. Not compiled on macOS yet (UNVERIFIED).

# 0.64.5 (69) — Clock while paused, whole watermark on the lock screen, guided performance check

From the owner's test of 0.64.4 on 5 December 2026: the lock screen showed his chosen screen saver (the 0.64.4 fix works), but its watermark was cut off at the left edge; the desktop clock showed 16:02 at 16:05 while the wallpaper was paused on battery; Measure Performance (debug build, stopped after 28 s, 3 s with the window closed) reported 644 MB with the window open. Not compiled on macOS yet (UNVERIFIED).

- **Clock while paused:** a paused scene view (desktop or clock layer over a video) redraws once at each new minute, or each second when the clock shows seconds (`MetalSceneView.updateClockTicker`, `nextClockChange`). Before, pausing froze the clock at the last minute drawn.
- **Watermark on the lock screen:** the copy macOS shows (desktop and screen saver) is now cut to the display's exact shape around the wallpaper's crop point (`DesktopStandIn.cropped`), so macOS no longer crops its sides, and the watermark sits 3.5% in from the edges. The crop point is part of the copy's file name, so older uncropped copies are not reused.
- **Guided performance check:** one minute with the window open, then the check asks to close the window (its window comes forward), waits 10 seconds for memory to settle and measures one more minute; it finishes on its own. A part shorter than 20 seconds is reported as "too short to judge" instead of failing.
- **⌘R runs the Release build:** the shared scheme's Run action now uses Release without the debugger, so tests on the owner's Mac measure what users get. To debug, choose Debug in Edit Scheme. CI is unaffected (it names its configuration).
- Translations in all seven languages; new `Release0645Tests`; `Release0643Tests` and `Release064Tests` updated.

# 0.64.4 (68) — Lighter, smoother, and the screen saver on the lock screen

From the owner's test of 0.64.3 on 5 December 2026: Activity Monitor showed 755 MB, and Help → Measure Performance reported 709 MB average with the window open, 505 MB with only the (paused, still) wallpaper, 87.1% of frames on time and a 278 ms pause. That run was a debug build started from Xcode, which uses more than an App Store build. The chosen screen saver did not show. Not compiled on macOS yet (UNVERIFIED); new figures come from the owner's next check.

- **Pictures at the display's size:** `MetalSceneView.desktopPixelLimit` loads a desktop still at the size its display needs (Fill: covering size, Fit: fitting size, plus 8% for the depth tilt), keeping the picture's own colour space. A 5504×3072 wallpaper on a 2940×1912 MacBook display now needs about 29 MB instead of 65 MB. The same applies to plain stills (`ImageDesktopView`) and still screen savers. `WallpaperEngine.pictureSize(at:)` reads the size from the file's header instead of opening the whole file to check it.
- **Depth model released after use:** `DepthMapService` lets go of the Core ML model once no depth map is being made; maps stay cached on disk.
- **Shader prepared once:** the scene shader and its three pipelines are compiled once per GPU and shared, instead of from source on the main thread for every new effects view (every wallpaper change and every details panel).
- **Two frame buffers:** effect views keep two drawables instead of three.
- **Smaller caches:** card previews 64 MB (was 96 MB), downloaded thumbnails 32 MB (was 48 MB).
- **Featured video on hover:** the large Featured card in Discover plays its video only while the pointer is over it.
- **Screen saver:** choosing a screen saver switches "Start the screen saver when the Mac is idle" on. While the Mac is locked or macOS's own screen saver runs (`com.apple.screenIsLocked`, `com.apple.screensaver.didstart`), each display with a screen saver of its own gets its picture as the macOS desktop picture (`DesktopStandIn.Purpose.screenSaver`, kept apart from the desktop's copy); the wallpaper's picture comes back on unlock. Whether the lock screen redraws with a picture changed after locking: UNVERIFIED until the owner tries it. The login screen after a restart still shows the wallpaper.
- **Measure Performance** now says whether the build was a debug build from Xcode.
- Translations in all seven languages; new `Release0644Tests`.

# 0.64.3 (67) — The complete 0.64, with Measure Performance

Built 5 December 2026 on `feature/0.64` at the owner's request: no more stages, one build containing all of 0.64 (0.64, 0.64.1, 0.64.2 and this). Not compiled on macOS yet (UNVERIFIED).

- **Help → Measure Performance:** a three-minute check (`PerformanceCheck`) of memory (Activity Monitor's figure, `ProcessMetrics.footprintBytes`), processor use per second, and smoothness from a display link on the main window (`FrameClock`, frames skipped while the main thread is busy). It splits the window-open part from the wallpaper-only part and compares them with the 0.63 targets (500 MB, 250 MB, 95% of frames on time). The report (`PerformanceSummary`) is in English, shown in the window and copied; nothing is sent or kept. This is the last open 0.64 item (measurements).
- Translations in all seven languages; new `Release0643Tests`.
- Website (Aether-Website `feature/0.64`, not deployed): focus point on upload, from the approved plan `Docs/plans/focus-point-on-upload.md`.

# 0.64.2 (66) — Screen Saver in the sidebar, a clear lock screen

From the owner's notes on 5 December 2026. Not compiled on macOS yet (UNVERIFIED).

- **Screen Saver page in the sidebar:** `SidebarSection.screenSaver` (stored as `screensaver`) shows `ScreenSaverPage`, under Playlists. Removed from Settings so it lives in one place. The page also explains that the lock screen and macOS's screen saver use the macOS desktop picture.
- **Clear instead of blurred:** `DesktopStandIn` now writes a sharp copy at the display's pixel size (at most 3840 on the long side; video: a frame at that size) as the macOS desktop picture. The Aether Engine watermark is drawn in unless it was removed with Support This Art (`-w` in the file name); after a purchase or restore, `refreshSystemDesktopPictures` replaces the copies. ADR 0013 updated.
- Translations in all seven languages; tests updated in `Release064Tests` and `Release062Tests`.

# 0.64.1 (65) — Polish, stage 2: filters, seasonal picks, Popular by keeps

Built 5 December 2026 on `feature/0.64`. Not compiled on macOS yet (UNVERIFIED).

- **Filters:** `WallpaperMood` (from palette colours and title/tag words), `ResolutionFilter` (4K, 5K, ultrawide, portrait) and an artist filter, in one Filters menu next to the colour filter in Discover.
- **Curated rows that change by themselves:** `CuratedCollections` — the season's picks (northern or southern hemisphere from the Mac's region, matched by title, tags and category) and New This Week (first seen in the last seven days; Just Added otherwise). No catalog change.
- **Popular by keeps** (approved plan, 5 December 2026): `KeepTally` counts minutes each Aether wallpaper is on a display (not while the displays sleep) and reports a wallpaper once after 24 hours in total, only with Share Anonymous Usage on (`POST /api/keeps`). `CommunityStore.keepCounts` reads `keeps` from `GET /api/ratings`; `LibrarySort.popular` orders by keeps, then rating count, then rating. Delete My Participation also clears the tally on this Mac.
- **Focus filter:** new "Resume paused playlists" option.
- Website part (not deployed): Aether-Website `feature/0.64` — keeps table and route, Artists view with emails and Featured Artist, 2 GB uploads, privacy policy line.
- Tests: `Release0641Tests`. Translations in all seven languages.

# 0.64 (64) — Polish, stage 1: restart, login screen, screen savers, clearer words

From the owner's testing on 4 and 5 December 2026. Not compiled on macOS yet (UNVERIFIED).

- **Starts at login without the window.** Restoring wallpapers, playlists, the menu-bar icon, shortcuts, widget buttons, iCloud sync and the 6-hourly check for new wallpapers moved from the main window into `AppServices`, which `AppLifecycleDelegate` starts at launch. Display changes, waking from sleep and new-arrival notices are watched there too, so they work with the window closed. Reopening the window no longer restores the wallpapers a second time.
- **Blurred macOS desktop picture (`DesktopStandIn`).** When "Match the macOS desktop picture to Aether" is on (the default), your own still images are used as they are and every other wallpaper as a small, heavily blurred copy, so restarts, force quits and the login screen show its colours instead of an unrelated picture. ADR 0013.
- **Screen saver per display.** New Settings → Screen Saver section (the old Screen Saver Mode card moved there). `IdleScreenSettings.screenSavers` (optional, display ID → wallpaper ID) picks a wallpaper per display; `ScreenSaverWindows` shows it in its own window above everything, with the watermark when it applies. Displays without one raise their desktop wallpaper as before.
- **Effects wake up at once.** `SystemStateMonitor` now also checks when Aether's windows change visibility and when apps hide, show, deactivate or quit, and again after 0.45 s and 1.1 s while windows finish minimising.
- **Widget:** the picture is drawn as content, so it stays visible when macOS dims desktop widgets (Widget style "Automatic"); how it looks dimmed is UNVERIFIED until tested.
- **Clearer words:** removed "R2 · N wallpapers · Up to date" and Download All from the gallery heading (a short note appears only if new wallpapers can't be checked), the Refresh Catalog toolbar button (menu: Wallpaper → Check for New Wallpapers), the Updates row in Settings → About, the CPU readout in Settings → Playback, codec and frame rate in Studio, and Export Diagnostic Log (Report a Problem already attaches anonymised diagnostics). "Catalog" became "Aether wallpapers"; error messages were rewritten in plain language; purchase and community messages are now translated.
- Removed the unused Publisher Packs screen and its installer, and the performance monitor view.
- New translations in all seven languages. Tests: `Release064Tests`.

# 0.63.6 (63) — Compiles in time on slower Macs

The owner asked to push 0.63.5 (62) on 4 December 2026. Its paid macOS check (CI run 47428004174) stopped at `swift test`: the compiler could not type-check two expressions in time on GitHub's Mac. 0.63.4 (61) had compiled on the owner's faster Mac. Not compiled on macOS yet (UNVERIFIED).

- The microphone callback for the sound visualiser is now two small helper functions with plain types (`AudioBands.listen` and `AudioBands.smoothed`).
- The main window's long chain of modifiers is split into four smaller pieces, in the same order as before.
- No change in what the app does.

# 0.63.5 (62) — Painting an effect's area, made clear

From the owner's testing of 0.63.4 (61) on 4 December 2026: the painter started with the effect everywhere, so painting changed nothing visible, and there was no brush outline. Not compiled on macOS yet (UNVERIFIED).

- A new painted area starts empty: the picture is dimmed and says "Paint here". Where you paint, it brightens and the effect itself appears live (for pictures), exactly where it will show on the desktop.
- Three numbered steps at the top: paint where the effect should show, switch to Erase to take parts away, save.
- A brush outline follows the pointer at its real size: solid for Paint, dashed for Erase.
- Undo (⌘Z), Fill All and Clear All. Save waits until something is painted.
- On the effect's card: "Shows on the whole picture" or "Shows only in a painted area", with "Paint an Area…" or "Edit Painted Area…" and "Show Everywhere".
- 0.63.4 (61) compiled on the owner's Mac with all 198 tests passing.

# 0.63.4 (61) — Closing the window no longer stops Aether

From the owner's testing of 0.63.3 (60) on 4 December 2026. Not compiled on macOS yet (UNVERIFIED).

- Closing the main window stopped the app ("Cannot form weak reference" in `MainWindowCoordinator.register`): while the window was being freed, it was registered again as the main window. The window is now registered one turn of the main loop later, never during a view update, and a window that has started closing is never taken back. Aether keeps running in the menu bar after the window closes, as intended.
- Fixed the "Publishing changes from within view updates" warning from the calendar line's settings object, which set its permission state while a view was creating it.
- 0.63.3 (60) compiled on the owner's Mac; 196 of 197 tests passed. The failing test still expected 14 effects; it now expects 15.
- New test: a closed window is not registered again, and showing the window afterwards builds a new one.

# 0.63.3 (60) — Stage 2: Studio for artists, sound visualiser and calendar line

Stage 2 of 0.63, on top of 0.63.2 (59). Not compiled on macOS yet (UNVERIFIED).

Studio for artists
- **Paint where an effect shows:** every effect has "Paint Where It Shows…" (in Studio and in a wallpaper's Effects tab). Drag over the picture with a soft brush to show or hide the effect; "Show Everywhere" goes back to the whole picture. The painted area is a 32 × 18 grid that travels with the wallpaper and inside Scenes.
- **Artist sliders:** in Studio, an artist can offer an effect's strength or speed as a slider with their own name ("Snowfall"). People who use the Scene see these under "From the artist" in the Effects tab. Names are one line, at most 32 characters.
- **Preview clips:** "Export Scene…" records a 6-second preview clip by default (the picture with its effects, or the start of the video, up to 1280 pixels, H.264) and stores it in the `.aetherscene` file. If recording fails, the Scene exports without it and says so.

Effects and the clock
- **Sound visualiser:** a new effect with bars along the bottom in Aether's violet-to-ember colours, moving with eight sound bands from the microphone. It works over videos too. Only eight numbers are worked out from the sound; nothing is recorded or sent.
- **Calendar line:** the clock can show the next calendar event ("14:00 · Team meeting", "Tomorrow 09:30 · Dentist", "All day · Holiday"). Off by default; turning it on asks for calendar access once. Only the event's time and title are read, on this Mac. If access is refused, the clock settings say where to allow it.

Under the hood
- New entitlement `com.apple.security.personal-information.calendars` and calendar usage text (App Store and direct-download builds).
- Scene files may hold one optional preview clip (role "clip", MP4/MOV/M4V, at most 40 MB). Versions before 0.63.3 can't open Scenes that contain a clip or the visualiser.
- 2 GB resumable downloads were already in the app since 0.56; publishing files above 512 MB remains a catalog decision for the owner.
- Website (draft PR #15, not deployed): accepts and checks preview clips, painted areas, artist sliders and the visualiser in Scene uploads, and plays the clip on the admin review card.

Tests
- New Release0633Tests: sound bands, the visualiser's place, mask painting and decoding, artist slider labels, Scene clip rules, clip sizes, recording a real preview clip, the next event and the calendar line on the clock.

# 0.63.2 (59) — Edit playlists that follow your favourites

From the owner's testing of 0.63.1 (58) on 4 December 2026: clicking Edit on a playlist that follows favourites only showed its pictures, with no way to add or remove one. Not compiled on macOS yet (UNVERIFIED). Stage 2 of 0.63 follows as 0.63.3 (60).

- The playlist editor has the same "Choose wallpapers / Follow my favourites" switch as New Playlist. Switching to "Choose wallpapers" keeps the wallpapers the playlist shows now, in the same order, and then lets you reorder them; switching back follows favourites again (the hand-picked list is kept, not deleted).
- In a playlist that follows favourites, "Add Wallpapers…" and the Add tile let you pick wallpapers that get a heart, and the × on a picture takes its heart away ("Take the heart away"). A line above the pictures explains this.
- 0.63.1 (58) built in Xcode on the owner's Mac and all 187 tests passed; the details panel now shows wallpapers in their real colours.

# 0.63.1 (58) — Playlists redesign and fixes from testing 0.63

From the owner's testing of 0.63 (57) on 4 December 2026. Not compiled on macOS yet (UNVERIFIED). Stage 2 of 0.63 (Studio 2, live elements, 2 GB downloads) follows as 0.63.2 (59).

Playlists
- New Playlist and Add Wallpapers show wallpapers as small pictures in a grid, each with a check circle, instead of a list of names with a blue selection. A filter (All, Pictures, Videos), a name search and Select All / Clear Selection sit above the grid; the footer shows how many are selected.
- New Playlist: "Choose wallpapers" or "Follow my favourites" is one switch at the top; Shuffle is an Aurora switch. The chosen wallpapers keep the order they are shown in.
- Open a playlist (Edit) to see its wallpapers as pictures, numbered when it plays in order. Drag a picture to move it, remove it with the × in its corner, or click the "Add Wallpapers" tile at the end to add more at any time. Wallpapers that aren't downloaded say so on the picture.
- Each playlist card shows Start (or Stop / Resume), Edit and a Delete button instead of a "…" menu that was easy to miss.
- Playlist pictures are plain stills or video posters, not live effect previews, so the page stays light.

Fixes
- Previews with effects or depth (the details panel and some cards) showed orange and red wallpapers blue: the smaller preview picture reached Metal with red and blue swapped. Pictures are now converted to RGBA before upload.
- Previews reported twice their pixel size on Retina screens; they now report their real size (the one failing test in 0.63 (57)).
- Two scroll-wheel handlers no longer pass NSEvent out of the main actor (Swift 6 warnings in Xcode).

Tests
- New: a red preview picture stays red after upload to Metal.

# 0.63 (57) — Your choice wins, Playlists and smoother browsing (stage 1)

From the owner's testing of 0.62 (4 December 2026). Stage 2 (Studio masks, artist sliders, preview clips, the calendar line on the clock, the music visualiser and 2 GB downloads) follows as 0.63.1 (58). Not compiled on macOS yet (UNVERIFIED).

Playlists and your choice
- The Automation page is now called Playlists, with a new icon and the subtitle "Let your wallpapers change on their own: in playlists, by time of day or on a schedule."
- When you choose a wallpaper yourself (details panel, Quick Look, a dragged card, menu-bar favourites, Shortcuts, Studio, keeping a 15-second trial), a running playlist or Time of Day pauses on that display only. A note at the bottom of the window says so with Resume and Dismiss; the playlist card shows "Paused because you chose a wallpaper" with Resume; the menu bar has Resume Playlist. Playlists changing wallpapers on their own, retries and restored assignments do not pause anything.
- The pause is saved, so it survives quitting; starting or stopping a playlist clears it.

Details panel and controls
- The close button sits at the top of the panel as a solid dark circle with a white outline, no longer hidden over the preview. Clicking empty space in the gallery closes the panel.
- New violet segmented controls and sliders replace the blue system ones in the details panel, Discover, Studio, cropping, Scene layers, clock design and wallpaper actions.
- Span Across Displays shows for pictures and videos, with the help text "Spread one picture or video across all displays, following their arrangement".

Speed and memory
- Gallery cards, previews and Scene previews decode pictures at the size they are shown (480, 960, 1600 or 2400 pixels) instead of full size; caches have size and count limits and are cleared when the main window closes.
- Hover effects wait while you scroll; card shadows appear only on hover; badges use solid fills instead of blur.

Displays
- Span Across Displays works for videos: each display shows its part, and all start together.
- A display can be a copy of another (Settings → Displays → Copy of) and follows its changes.
- Intro at login (Settings → General → Startup): a video plays once on every display when Aether starts at login, then your wallpapers return. Needs Launch at login.
- HDR videos play with their full brightness range on displays that support it; Settings → Displays says whether this Mac can.
- Catalog wallpapers can carry a focus point (`focusPoint`), used as the starting crop on screens with a different shape.

Fixes
- A full-screen app pauses only the display it is on, detected per screen, including after switching Spaces.
- Quitting Aether stops playback and audio, closes desktop windows and restores the desktop if the intro was still playing.
- Time of Day status says "Day wallpaper · local time" instead of "Day profile".

Import from Wallpaper Engine
- File → Import from Wallpaper Engine… reads a Wallpaper Engine item folder or a Workshop folder (two levels), imports video items (MP4, M4V, MOV) with their titles, and skips scene, web and app items because they contain code. File paths that leave the item folder are refused.

Not built in this stage
- Popular ranked by how many people keep a wallpaper: a storage plan is written in Docs/plans/popular-by-keeps.md and waits for the owner's approval. Popular still means most ratings.

Tests
- New Release063Tests: pause and resume, saved pause, older automation files, preview sizes, slider snapping, span frames, full-screen detection, login launch, Wallpaper Engine parsing and scanning, focus point encoding.

# 0.62.1 (56) — Artist, not Author

- Every place in the app that credited a wallpaper's maker now says Artist instead of Author: the Artist row in a wallpaper's details, the search hint (titles, tags, artists, colours, collections and categories) and the wallpaper-pack import note. Translated into all seven languages.
- Removed two unused translations that still said "author".
- Internal names (`author`, `authorURL`, `SidebarSection.author`) and the catalog format are unchanged, so existing libraries, catalogs and Scenes keep working.

# 0.62 (55) — Clean-up and redesign

From the owner's testing of 0.61 (3 December 2026).

Effects and the clock
- Adding, changing, reordering or removing an effect updates the desktop straight away; no need to apply the wallpaper again. The same goes for the clock, depth and a Studio clock design.
- One clock for every wallpaper, set up in any wallpaper's Effects tab (preset, style, colour, greeting, size and a position for each display). "Its own clock" and the clock in Settings are gone. A Scene shows its artist's clock design until you choose Use My Clock.
- The cursor trail, trail colours and the light that follows the pointer are only in the Effects tab. For a video wallpaper, the same tab has "Show on video wallpapers".

Settings
- Redesigned to match the app: a sidebar (General, Playback, Displays, Shortcuts, Backup & Sync, Storage, About), glass cards and Aurora switches, no blue accents or focus rings.
- The Settings → Effects tab is gone. Transitions, saving energy, screen saver mode, the battery frame rate and the microphone are in Playback; depth and preview caches are in Storage.
- "Animate wallpaper changes" and the transition style are one choice: None, Fade, Slow Dissolve or Slide.
- Playback quality starts at Maximum. A saved Balanced (the old default) moves to Maximum once; Efficient and Maximum stay as chosen.
- Removed duplicates: Stop All Wallpapers (in the menu bar and the Wallpaper menu), Try It Now for screen saver mode (Wallpaper → Show Wallpaper Over Everything), the status and display count rows, and an unused copy of the menu-bar menu in the code.

Browsing
- The category chips show soft fades and arrow buttons when more are hidden, scroll with a mouse wheel, and have an All Categories button.
- Sorting moved from the toolbar into the chip row and shows the current order ("Sort: Newest"). New Popular order (most ratings first); Rating is now called Top Rated.
- Selecting several: the circle on a card works, it no longer covers the Static/Animated badge, Shift-click selects a range and ⌘A selects every wallpaper shown.
- The Scenes collection shows only artists' Scenes, imported .aetherscene files and your own Studio work, not catalog wallpapers you added effects to.
- Page titles appear once, in the page, not again in the title bar.

Automation
- Redesigned: a 24-hour timeline of your day (dawn, day, dusk and night with their wallpapers, schedules and the current time), playlist cards with a strip of their wallpapers and the next change, and the same look as the rest of the app.
- Open a playlist to see every wallpaper, drag to reorder, remove, add more, rename, or change its interval and shuffle. Drag a wallpaper card from Discover or Library onto a playlist to add it.
- Time of Day editor: drag the dots on the timeline to change when each part of the day starts.

Under the hood
- The project file now names the owner's team for the app and the widget, so both are signed the same way.
- The version check also fails when README.md or CHANGELOG.md does not match the version, and runs on every push.
- Per-wallpaper clocks from 0.61 (`Aether.WallpaperClocks.v1`) are no longer read; Scenes whose artist clock you replaced are stored in `Aether.ArtistClockOff.v1`.

# 0.61 (54) — The whole roadmap in one update

Effects and scenes
- The cursor trail, the light that follows the pointer, the clock and particle effects (snow, rain, embers, dust, fireflies, light rays, lightning) now work over video wallpapers too (Settings → Effects, on by default).
- Seven new effects: Water Ripple, Heat Shimmer, Gentle Sway, Lightning, Colour Pulse, Soft Bloom and Vignette. Effects that move the picture itself work on still images.
- Effects draw at no more than 30 frames per second on battery (can be turned off).

Clocks
- Clock colours: White, Warm White, Aurora, Sunset, Ice, Gold and Dark Ink.
- An optional greeting ("Good morning", with your name if you add it).
- Clock presets: five built-in looks, plus looks you save.
- A different clock position for each display.
- A clock just for one wallpaper (its Effects tab), and artists' clock designs in scenes.

Changing wallpapers
- Transitions for every wallpaper, including videos and playlists: Fade, Slow Dissolve or Slide.
- A display pauses its animation while a window covers all of it, and resumes when you can see it again.
- Screen saver mode: after the idle time you choose, your wallpapers, effects and clock fill the screen until you move the pointer or press a key. It never starts during full-screen video or presentations. App Store apps can't install a real macOS screen saver, so this lives in Aether.

Time of day and Focus
- Optional dawn and dusk wallpapers alongside day and night (Automation → Time of Day).
- A wallpaper for each Focus: System Settings → Focus → choose a Focus → Add Filter → Aether Engine. The previous wallpaper comes back when the Focus ends.

Browsing
- Quick Look: press Space on a wallpaper to see it full size; arrow keys move to the next one, Return applies it.
- Arrow keys move between wallpapers in the gallery.
- Drag a wallpaper card onto a display in the sidebar to show it there.
- Discover has a rotating featured carousel and rows for Scenes, Top Rated, In Motion and Just Added.
- New Scenes filter; colour filter and colour search ("blue", "Blau"); recent searches.
- Select several wallpapers to favourite them, add them to a playlist or remove them together.

Studio (formerly Edit Imports)
- Add effects and a clock design to your own pictures and videos, with a live preview.
- Export as an .aetherscene file that anyone with Aether can import. Scenes contain only your picture or video and settings, never code; every file is checked before it is used.
- Submission checklist (4K, smooth playback, credit) and a link to submit to the community.

Library and sync
- Importing a file that is already in your library opens the existing wallpaper instead of copying it again. Storage → Select Duplicates finds extra copies.
- Back up and restore favourites, effects, clocks, playlists, schedules and preferences (Settings → General).
- Optional iCloud sync of favourites, playlists and effect settings (off by default; no Aether account).
- A Now Showing desktop widget with Next and Pause buttons.

Help
- Help → Report a Problem writes an email to Aether support, with optional anonymised diagnostics you can read first.

Under the hood
- New widget extension target; the app and widget share an app group. iCloud key-value storage entitlement.
- CI runs the Mac checks only when asked, to stay within the free GitHub plan.

# 0.60 (53) — Atmosphere effects, fixes and quality of life

- Fixed: the white horizontal band across the window background. The glow lights are now soft round lights that fade out completely before any edge.
- New atmosphere effects for still wallpapers, in the Effects tab:
  - Snow;
  - Rain;
  - Floating Dust;
  - Fireflies;
  - Light Rays.
  They join Fog and Embers; up to four can be combined.
- A soft light that follows the pointer over the desktop (Effects tab and Settings → Effects, off by default).
- Shuffle skips the last ten wallpapers it showed (or half of a small playlist), so the same ones don't come back too soon.
- New Downloaded filter in Discover for catalog wallpapers saved on this Mac.
- Aether reopens on the section you used last.
- The menu-bar menu has a Favorites submenu.
- A polite App Store rating request after real use: six applied wallpapers over at least three days, once per version. Apple decides whether it is shown.
- Release notes page (aetherart.app/changelog.html) published with entries up to this version.

# 0.59 (52) — Polish from Aurora testing

- What's New and the welcome screens no longer move: the background glow only drifts in the main window, and the drift is attached to the lights alone, so it can't shift the content in front of it.
- No blue focus rings around a clicked wallpaper card or the search field (keyboard focus still works).
- Light, Dark and System appearance now applies to the whole app at once (every window, Settings, sheets and menus) instead of one window later, which made it unreliable.
- The details button says **Apply**, **Applied** when this wallpaper already shows on the chosen display with these settings, **Apply Changes** when only the scaling or position changed, or **Download & Apply**. The display name moved out of the button, so it is never cut off.
- Rating stars sit right under Apply. Report a Problem and the privacy note stay in the Details tab.
- Clearer wording:
  - the details tabs are Display, Effects and Details;
  - "Living Scenes" is now **Effects** (Settings → Effects);
  - "Depth tilt" is **3D depth**;
  - "Let the main subject cover the clock" is "Place the clock behind the main subject";
  - "Presentation" is **Scaling**, and "Best variant" is **Best version**;
  - "Delete Download" is **Remove Download**;
  - "Scene Layers · Experimental" is "Atmosphere (experimental)";
  - "Report…" is "Report a Problem…";
  - the Library chips are Imports & Downloads, History and Edit Imports;
  - "My Library" is **Library**, "Refresh Library" is **Refresh Catalog**, and the sidebar status says "Running on …".

# 0.58 (51) — Aurora redesign and test fixes

- Fixes from owner testing of 0.57 (3 Dec):
  - Depth uses one tuned strength and softened depth edges, so outlines no longer tear; the strength slider is gone (depth is on or off). Depth maps regenerate once (cache v2).
  - The details preview of the running wallpaper no longer turns black: paused scene previews redraw when resized or when their depth map arrives.
  - The blue selection ring around wallpaper cards is removed.
  - The downloads badge stays inside the toolbar instead of being cut off.
  - Delete Wallpaper is a red button under Try for 15 Seconds; the ⋯ menu is gone and Rename is a pencil next to the title of imports.
- Aurora redesign (owner approved 3 Dec; the classic design is kept on branch `design/classic-0.57`):
  - The window glows with the selected or hovered wallpaper's colours as two slowly drifting lights on the brand's night colour (still in light mode; motion off with Reduce Motion).
  - Sidebar: Discover, Community, Library and Automation, then Your displays with a mini preview of each screen (click to open its wallpaper), Support This Art, Import, and the live status with pause. New Arrivals, Favorites and categories are now filter chips above the gallery; History and Studio are chips in Library.
  - The footer is gone: status and pause are in the sidebar, Settings is in the toolbar, Restore Purchases is in Settings, and a slim bar appears only for imports or playback problems.
  - Cards glow in their own colours on hover, show "On <display>" for running wallpapers and a heart on hover; selection is a thin light edge.
  - Details are always a floating side panel (beside the gallery in wide windows, over it in narrow ones): preview, title, a gradient Apply button with Try and Favorite, then Display / Living / Info tabs, with Delete at the bottom. Living holds depth for this wallpaper plus the cursor trail and clock settings.
  - Logo-gradient buttons, switches and selected sidebar item.
- "Full release notes" and Help → Release Notes open aetherart.app/changelog.html at this version.
- From this version on, every build handed over for testing gets its own version and build number.

# 0.57 (49) — Living Scenes (batch 1: depth, cursor trail, clock)

- Living Scenes for still wallpapers (Settings → Living Scenes, on by default except the clock):
  - Depth tilt: Aether builds a depth map on the Mac (Depth Anything V2 Small, Apple's Core ML conversion, Apache-2.0, bundled at about 25 MB) and the scene tilts gently with the pointer. If the model can't load, macOS subject lifting (Vision) separates the subject from the background; if that fails too, a soft ground gradient is used. Maps are cached in ~/Library/Caches (regenerated if removed; "Clear Depth Cache" in Settings). Depth can be switched off per wallpaper in its details; the details preview tilts with the pointer.
  - Cursor trail: a glowing ribbon with sparks follows the pointer where the wallpaper is visible (Aurora, Ember, Frost, Moonlight). Reading the pointer position needs no permission.
  - Desktop clock (off by default): four styles (Thin, Bold Aurora, Rounded, Editorial), six positions, size, seconds and date. It follows the Mac's language and 12/24-hour setting, keeps clear of the menu bar, notch and Dock, and with depth on the main subject can overlap it.
- Living stills render only when something changes (pointer, clock, animated layer), so a resting desktop costs almost nothing. Everything pauses with the existing pause rules and Reduce Motion. Spanned stills keep the plain image path.
- What's New updated for 0.57. New strings in German and Arabic.
- New Release057Tests.

# 0.56 (48) — Try, undo, community and shortcuts everywhere

- Import: files that are not images or videos (text, PDF, archives…) are refused with a clear "isn't a supported wallpaper file" message instead of a video-decoder error. This applies to the file picker, drag and drop, and wallpaper packs.
- Try before applying: "Try for 15 Seconds" (⌘T) shows a wallpaper on the chosen display with a countdown, then Keep or Revert. It also appears in the menu bar during a trial.
- Undo: a toast after each change ("Applied … · Undo", ⌘Z while visible). Wallpaper → Undo Wallpaper Change (⌥⌘Z), the menu bar and Shortcuts are also available. Up to 20 steps; applying to several displays at once counts as one step; Stop All Wallpapers is undoable.
- Pause for a while: 1 hour, until 7:00 tomorrow, or until next login. Available from the footer (right-click), the Wallpaper menu, the menu bar and Shortcuts. It resumes automatically, including after sleep or relaunch.
- Global keyboard shortcuts: Next / Previous / Pause work while Aether is in the background. The defaults are ⌃⌥⌘→, ⌃⌥⌘← and ⌃⌥⌘P, customizable in Settings → Shortcuts. Conflicts with other apps are flagged.
- Downloads: "Download All (n)" in galleries, plus a Downloads toolbar panel with progress, queue, pause/resume, cancel and retry.
- Storage: totals for imports versus catalog downloads, and "Select Unused Downloads". Optional automatic removal of catalog downloads unused for 30 days (off by default; never removes imports, favourites, wallpapers on screen or in a playlist).
- Community: a new sidebar section for artist wallpapers (catalog collection "Community") with a Submit Your Art banner. Author names in wallpaper details open an author page; an optional https artist website (`authorURL`) is shown.
- What's New: shown once to people updating (never on a fresh install). Help menu: Welcome to Aether, What's New, Submit Your Art, Aether Support.
- Optional notifications (Settings → General): new catalog wallpapers, and downloads finished while Aether is in the background. The catalog refreshes every 6 hours while Aether runs.
- Downloads resume where they stopped (HTTP Range into a content-addressed `.partial`, verified by SHA-256). Catalog assets up to 2 GB are accepted. Publish files above 512 MiB only once 0.54/0.55 are rarely used, because those versions reject the whole catalog. Stale partial files are removed after 7 days.

# 0.55 (47) — Multi-display, Shortcuts and safer updates

- Next / Previous Wallpaper: menu bar, Wallpaper menu (⌥⌘→ / ⌥⌘←) and Apple Shortcuts. Next follows the active playlist, then favorites, then all downloaded wallpapers.
- Apple Shortcuts and Siri: Next Wallpaper, Previous Wallpaper, Set Wallpaper and Pause or Resume Animation.
- Span Across Displays: one still image spread over every display, following the macOS arrangement; re-sliced when the arrangement changes.
- Newly connected displays get the main display's wallpaper (Settings, on by default). Displays the user cleared are never refilled.
- Optional: set your own still images as the macOS desktop picture too, so the lock screen and Mission Control match. Catalog and pack art is never copied out.
- Menu bar menu rebuilt: per-display rows, Apply to All Displays, localized titles.
- Wallpaper details: "Showing on …" label; the preview keeps the display's shape without black bars in small windows.
- Security: wallpaper packs can no longer point at local or private network addresses; update manifests must carry a valid Ed25519 signature from the key embedded in the app (`Packaging/sign-update-manifest.py`).
- Privacy: diagnostics use anonymous identifiers instead of wallpaper titles and display names, and hide the user folder.
- Status and error messages are now translated into German and Arabic (485 strings).
- Export compliance declared in Info.plist (no non-exempt encryption), so uploads no longer ask.
- New Release055Tests.

- Fix: wallpapers applied to a second display (any display not at the top-left of the arrangement) were invisible although the app listed them as applied. The desktop window was created with a global frame that AppKit treats as screen-relative, placing it off-screen. Reported by a tester on a Mac mini with two displays.
- Catalog, thumbnails and downloads now come from the cached custom domain `cdn.aetherart.app`, falling back to the original `r2.dev` URL for the same object. Integrity checks are unchanged; already-downloaded wallpapers are not re-downloaded.

# 0.54 (46) — Redesign, display map, German and Arabic

- Fix Dark mode: the main window now paints an opaque background under the wallpaper tint, so content no longer turns light grey behind white text. Tint is subtler and weaker with Increase Contrast.
- Shared design tokens (spacing, radii, type), section-specific page subtitles, merged count/filter row and a Featured banner that shows catalog artwork with its title.
- Cards gain hover lift, a selection ring and a single combined VoiceOver description with favorite/details actions.
- Footer condensed to one row (status, purchase, pause, settings); the per-display list expands on click.
- Onboarding reduced from five text pages to three steps.
- Wallpaper details: visual display-arrangement map for multi-display Macs and Apply to All Displays.
- Wallpaper menu: Refresh Catalog (⌘R), Add/Remove Favorite (⌘L), Close Details (⇧⌘W); Apply ⌘↩, Apply to All ⇧⌘↩.
- German and Arabic localization of the interface (427 strings); catalog metadata stays untranslated.
- New DesignBatchTests.
- Settings privacy text now matches the App Store privacy label and website policy (optional usage sharing, ratings/reports); Quick Guide lists the new shortcuts.

## Included stability work

- Launch-time library rediscovery reads image headers only; video dimensions and palettes are filled in asynchronously after launch instead of decoding every file on the main thread.
- Import palettes sample a 512-pixel thumbnail/frame with one Core Image context instead of full-resolution media.
- Replace deprecated synchronous AVFoundation track access and remove the Swift 6 Sendable warning in the compatibility exporter (warning-free app sources).
- PR validation now runs the packaged launch smoke test, which also fails on excessive resident memory or memory growth during the first 30 seconds.
- New StabilityBatchTests; AGENTS.md records delegated ownership and batch-scoped validation CI. Website unchanged. 

# 0.53 (45) — Toolbar and rotation controls

- Remove the centre toolbar icon and duplicate top Settings action; open sort choices directly from the arrows.
- Numeric playlist rotation intervals with Minutes/Hours/Days in new and existing playlists; preserve legacy minute durations and reject invalid drafts.
- Bound interval arithmetic, preserve the active countdown when toggling Shuffle, and back up duplicate/colliding library IDs before recovery.
- Include matching app and Xcode source ZIPs in each downloadable build.
- Update README; expand regression tests and native playlist captures. Website unchanged.

# 0.52 (44) — Layout and browsing update

- Native top toolbar with section title, gallery search/sort, catalog refresh and Settings.
- Rating sort across gallery sections; rated items first, highest average first, with stable title/ID ties.
- Width-constrained responsive grid with complete columns; compact three-line thumbnail captions.
- Apply/Download & Apply directly under Author; existing selected-display, crop and presentation settings still apply.
- Remove the obsolete bottom report link and its email form; catalog Community Report remains available.
- Preserve the 0.51 footer/Studio fixes. Website changes excluded. Release acceptance gates remain in RELEASE_CHECKLIST.md.

# 0.51 (43) — In development

Footer and Studio layout fixes; compatible video import fallback; Aether Monogram icon source; catalog ratings and reports; optional community metrics. Requires backend configuration, extended decoder packaging and macOS acceptance before release. See Docs/Release-0.51.md.

# 0.50

- Tag all 49 published wallpapers; keep catalog tags, categories and titles read-only while personal imports remain editable.
- Add New Arrivals and persistent viewed badges, favorites-driven rotation, display-targeted playlists and separate day/night collections.
- Remember monitors with persistent display UUIDs and migrate older assignments; refresh crop controls when switching wallpapers.
- Add reviewed problem reports, accessible gallery keyboard controls, support-purchase disclosure and visible Restore Purchases in the footer.
- Explain the first download/apply flow and optional support purchase during onboarding. Preserve the last working catalog on invalid updates.
- Advance the app version and archive build together to 0.50 (42).

# 0.48

- Host the video renderer in a dedicated AVPlayerLayer root view shared by desktop and previews, with explicit frame updates before window layout.
- Attach pending videos to transparent desktop windows before waiting for a frame, preserving the previous wallpaper during loading and on failure.
- Validate a decoded source frame independently of window visibility; show that frame until the native video surface becomes ready. This avoids rejecting videos just because the wallpaper is covered by another app. No interpolation or speed adjustment is involved.
- Include player/item state and rendering dimensions in timeout diagnostics rather than assuming every timeout is a file-format problem.

# 0.47

- Remove video playback speed controls and the experimental frame interpolation pipeline. Desktop videos and previews always use their original timing, including previously saved slow-motion assignments.
- Keep the current wallpaper until a replacement video has a decoded frame ready. Failed or timed-out replacements show a recovery error rather than hiding the desktop with a black surface.
- Cancel superseded video applications and pending windows on Stop, display removal, or deleting the wallpaper. Keep trimming, looping, pause policies and audio controls.
- Compile the App Store Xcode archive as part of release validation.

# 0.46

- Replaced bundled concepts with the R2 collection: 16 high-resolution stills and Sakura Sanctuary video.
- Added catalog refresh, small thumbnail previews, verified downloads with progress/cancellation, and offline playback.
- Preserved personal imports, favorites, scene edits and catalog purchase rules.

# Changelog

All notable Aether changes are recorded here. Development releases follow the owner-defined sequence in `VERSIONING.md`.

## [Unreleased]

### Planned

- Signed distribution, notarization, and production update hosting
- Accounts, payments, cloud sync, and an online premium catalog

## [0.45] - 2026-11-12

### Added

- Automatic local slow-motion frame interpolation through VideoToolbox on supported Apple hardware with macOS 15.4 or later.
- Share the retimed playback path between desktop windows and previews. Preserve saved speed/loop settings and original files; prepared derivatives play at 1x to avoid applying speed twice.
- Debounce speed changes, serialize native sessions, coalesce matching requests across displays, cancel unused preparations, and retain standard playback on failure or unsupported media.
- Bound prepared loops to 30 source seconds, SDR up to 4K, 60 fps at 4K or 120 fps at 1080p. Use display refresh rate within those limits. Keep a 1 GB local cache with a 512 MB per-copy ceiling and active-copy leases.
- Preserve original audio playback by using standard playback when unmuted; prepared copies are silent.
- Add timeline/invalid-input tests, actual movie reader/writer fixture tests, cancellation checks and a hardware-gated native interpolation probe.

### Validation limits

- Machine tests cannot establish visual quality or energy use on the owner's Mac. Motion estimation may introduce artifacts on cuts, occlusions or fast movement. TestFlight acceptance with the owner's sample is still required.

## [0.44] - 2026-11-12

### Changed

- Advance marketing version and Xcode archive build together: 0.44 (36). Add a release-version command and CI consistency checks.
- Wallpaper Studio reports the source video's nominal frame rate and estimated motion frames at the selected speed, with guidance for low-cadence slow motion. These are estimates, not measured display performance.
- Avoid redundant preview player rate writes on unrelated SwiftUI updates.

### Limitations

- Video playback does not synthesize intermediate frames. Arbitrary-speed motion interpolation is not implemented; a source clip is needed to distinguish source cadence from decoding stalls.
- The owner's new per-category still-image collection has not been supplied or integrated yet.

## [0.43] - 2026-11-07

### Verified build evidence

- Build 22 / Actions 42410771528 succeeded: all 57 tests, both startup responsiveness checks, Apple Silicon compilation and packaging passed.
- 80 native layout captures generated for human review. Dark-mode contrast and physical-Mac visual acceptance remain open; this update does not claim those fixes.

### Changed

- Retain compatibility with all 25 Wallpaper Engine Workshop genre labels while consolidating navigation into 13 main categories plus Unspecified.
- Group overlapping subjects/styles: Art & Design, Anime & Animation, Characters, Fantasy, Nature, and Sci-Fi & Technology. Keep granular saved/publisher genre metadata searchable rather than rewriting it to a broad group.
- Use the same compact groups in sidebar navigation, gallery filtering, card labels, pack review and category assignment. Keep personal tools above the scrollable category section.
- Migrate legacy Gaming/Other/Space/Minimal metadata to Game/Unspecified/Sci-Fi/Abstract without invalidating the saved library. Preserve old category names as search aliases.
- Reclassify bundled catalog entries to canonical labels. New genre names do not add new artwork or support for MMD/CGI authoring formats.
- Add source-taxonomy, compact-group coverage, metadata preservation, persistence/navigation, legacy decoding and unknown-category fallback tests; all six category regression tests passed in the approved workflow.

## [0.42] - 2026-11-07

### Published test-build evidence

- Build 21 / Actions 42407281605: 51 tests passed, both startup responsiveness probes passed, Apple Silicon ZIP packaged and uploaded.
- 80 native captures generated and compact samples spot-checked. CI constrained some requested heights; Dark-theme contrast flagged for follow-up. Physical Mac visual testing and production signing remain pending.

### Expanded scope

- Anime navigation/category with existing Static/Animated filtering and imported-media classification.
- Persistent per-display history (50 prior assignments), crop/rate-aware restore and clear confirmation.
- Thumbnail-based, largest-first storage management with multi-selection, active-use indicators and confirmed Trash cleanup.
- Unsaved loop preview and precise requested-time end/start poster comparison; optional static-image/scene crossfades respecting Reduce Motion.
- Live process CPU and resident-memory diagnostics, sampled only while the Performance panel is active.
- Experimental four-layer ordered Metal atmosphere editor (fog, embers, breathing light), per-layer enable/intensity/speed and persistent composition.
- Explicit opt-in microphone-loudness modulation; no recorded/uploaded audio and no automatic capture. Stop on playback suspension, stop-all and quit. System-audio capture is not included.
- Publisher JSON pack review/import with license disclosure, bounded HTTPS streaming, redirect checks and size/SHA-256 validation. Production catalog hosting and rights-cleared packs remain pending.
- Cached video posters replace inactive player instances in library/history/storage previews.
- Audio-input usage declaration/entitlement for packaged and hardened-runtime builds; Developer ID/notarization execution remains owner-dependent.
- One release workflow generates 80 native Light/Dark layout captures for human review, using isolated fixture media.
- Additional history, Anime, scene, pack-integrity, audio-scalar and diagnostics-model tests. None of the new native tests are reported as passed before macOS execution.

### Changed

- Reserve a separate bottom layout region for playback status instead of overlaying the main workspace.
- Keep Studio Apply/Export actions in a pinned adaptive footer; compact details sheets use available height.
- Centralize point-based window and inspector thresholds, with an 820 × 560 point minimum main window.
- Bound expanded per-display status height and truncate long media names in compact controls.
- Add branded onboarding with Back/Skip, direct import entry and background-playback guidance.
- Support multiple selected imports and file drops with visible progress; copy files and extract palettes off the main actor.
- Hide non-playable gradient placeholders and avoid featured fallback artwork during empty searches.
- Add right-click details, favorite, Finder, rename and Trash actions; show assignment badges and useful empty states.
- Downsample gallery image previews to a maximum 1600-pixel edge, with a bounded cache and clear-cache control.
- Surface save errors, preserve unreadable library state in a recovery copy, and refuse to trash files outside the app-owned library.
- Add an About quick guide, accurate local-data/update-check wording and product-polish regression tests.

### Validation

- Local static/configuration checks only; Swift compilation and native layout/interaction checks are pending an approved macOS build. No claim of all-resolution visual verification.

## [0.41] - 2026-11-07

### Fixed

- Portrait displays use oriented display-mode pixels and classify 4K/5K/6K using their long edge.
- Wallpaper variants prefer matching orientation when available; portrait previews use the target display shape.
- Imported portrait assets use orientation-independent resolution labels and validation thresholds.
- Dock reopen and menu-bar Open Aether share a registered main-window route: restore an existing window or recreate the closed SwiftUI window scene.
- Closing the last app window explicitly preserves background wallpaper playback.
- Reopening the main window no longer repeats startup wallpaper restoration or automation initialization.

### Added

- Original folded-aurora A icon source and macOS ICNS packaging for Finder and Dock.
- Per-display crop positioning for static images, video and Metal previews/rendering, saved with each assignment.
- Persistent My Library sorting by newest, name or resolution, alongside trimmed search.
- Local-time day/night profiles with separate wallpapers and a display target; active playlists take priority.
- Background automation independent of the main window and System/Light/Dark appearance guidance.
- Power and sleep protection continue updating through the system monitor with the main window closed.
- Crop layout, legacy-state decoding, sorting, time-boundary and theme mapping tests.
- Portrait-display classification, rotation and variant-selection regression tests.
- Native window-coordinator tests for reusing a hidden window and recreating a closed window.

## [0.40] - 2026-11-07

### Changed

- Replace the SwiftUI MenuBarExtra scene with an AppKit status item; rebuild its menu only on opening.
- Scope observable model updates to window views and commands rather than the App scene owner.
- Apply appearance directly to each native window with equality guards instead of scene preference propagation.
- Require a main-run-loop heartbeat during packaged-app launch tests; an alive but hung process fails.

### Investigation

- The supplied macOS 27.2 sample of 0.39 shows a busy SwiftUI graph/menu update loop and 2.3 GB footprint. These changes remove implicated integration paths; confirmation on the affected OS is pending.

## [0.39] - 2026-11-07

### Fixed

- Isolate preference observation and color-scheme changes from App scene construction to address the recursive SwiftUI scene-update crash reported on macOS 27.2.
- Use AppStorage for MenuBarExtra insertion and ignore duplicate menu-visibility writes.
- Use the openSettings action from a regular button instead of SettingsLink in the playback panel.

### Added

- A regression test for repeated visibility writes and packaged-app launch smoke tests with visible/hidden menu bar before artifact upload.

## [0.38] - 2026-11-07

### Added

- Persistent theme, wallpaper-color, animated-preview, startup-restoration and menu-bar preferences.
- Configurable 15/30/60 fps scene limit with a 15 fps ceiling in Efficient mode.
- Connected-display Settings tab and per-display Stop controls.
- Expandable playback status with per-display wallpaper names and pause reasons.
- Recovery panel with Retry, alternate wallpaper choices and import replacement actions.
- Preference persistence, invalid-value fallback and non-destructive reset tests.

### Improved

- Reachable Settings control with an accessibility label in the playback panel.
- Confirmation before resetting interface preferences and errors reported during diagnostic export.
- Diagnostics privacy copy reflects wallpaper titles and display names in logs.

## [0.37] - 2026-11-06

### Added

- Apply bundled concepts directly, restore them after launch, and use them in playlists and the menu bar.
- Persistent Done control in wallpaper details and actual concept resolution notices.
- First Metal scene prototype: drifting fog and embers with adjustable speed over static artwork.
- Persistent scene choices, live preview, per-display application and quality-dependent frame rates.
- Reduce Motion pauses desktop animations as well as previews.
- Developer ID signing/notarization helper and TestFlight feasibility checklist.

## [0.36] - 2026-11-06

### Added

- Automatic desktop animation pausing during display sleep and serious thermal pressure, with wake reconciliation.
- Pause-policy regression tests covering all 64 combinations of pause conditions.
- Media validation before import, including empty files and invalid video dimensions or duration.

### Fixed

- Studio previews use the selected display aspect ratio and accurate Fill/Fit presentation.
- Poster extraction runs asynchronously, shows progress and prevents duplicate export requests.
- Studio updates its selected display when monitors disconnect and disables Apply when inspection fails.
- Saving loop boundaries refreshes matching desktop assignments immediately.
- Deleting assignments for disconnected displays no longer leaves stale saved assignments.
- Maximum playback quality resets prior decoder resolution limits.
- Gallery cards animate only the selected preview and previews pause when the window is inactive.
- Studio uses the full workspace without a duplicate details pane and switches its media list to a picker in narrow windows.
- Studio titles use two-line truncation and a separate recommendations status to avoid filename wrapping.
- Constrain wallpaper media to its allocated bounds so large image dimensions cannot expand the details pane.
- Present wallpaper details in a scrollable sheet when the gallery area is too narrow for two columns.
- Stack display and presentation labels above their controls to preserve usable picker widths.
- Remove duplicated Concept Preview text from wallpaper details.

## [0.35] - 2026-11-06

### Added

- Wallpaper Studio for imported images and videos
- Media inspection for resolution, duration, codec, audio, file size, and compatibility warnings
- Persistent animated loop start and end points
- Poster-frame export, display selection, Fill/Fit preview, speed controls, and direct application
- Five original premium catalog concept previews across Gaming, Nature, Space, Abstract, and Minimal

### Improved

- Packaged-resource validation now requires all five concept preview images
- Catalog tests verify artwork discovery and decoding

## [0.34] - 2026-11-06

### Fixed

- Wallpaper details now use a constrained, interactive macOS split pane with a working close control
- Center-column headings adapt before text collapses into narrow character-by-character wrapping
- Opening wallpaper details preserves a usable minimum width for both content and controls

## [0.33] - 2026-11-06

### Fixed

- SwiftPM debug and XCTest resource discovery used by the packaged-catalog regression test

## [0.32] - 2026-11-06

### Fixed

- Launch crash caused by SwiftPM resource lookup inside the packaged macOS app
- Release packaging now verifies and installs the catalog and privacy manifest in standard app resource locations

### Added

- Regression coverage for locating and decoding the packaged wallpaper catalog

## [0.31] - Unreleased

### Fixed

- Swift 6.1 Core Foundation bridging for battery and full-screen monitoring
- Diagnostic log warning during the macOS test build

## [0.3] - 2026-11-06

### Added

- Menu-bar playback, wallpaper, playlist, and quality controls
- Automatic pausing on battery, in Low Power Mode, and for full-screen applications
- Efficient, Balanced, and Maximum playback quality modes
- Launch-at-login control and automatic desktop restoration
- Persistent playlists, shuffle, rotation intervals, and daily schedules
- Imported-wallpaper rename, category, deletion, and storage-management controls
- First-launch onboarding and local diagnostic export
- Privacy manifest and local-only Core Complete privacy model
- Bundled catalog manifest architecture with resolution variants
- Configurable HTTPS update-manifest client with version and checksum metadata

### Improved

- Display hot-plug reconciliation and window resizing
- Spaces and multi-display window behavior
- Accessibility and Reduce Motion behavior
- Settings organization and status visibility

## [0.2.0] - 2026-11-06

### Added

- Theme-based wallpaper navigation with motion-type filters
- Dynamic interface palettes derived from wallpaper media
- Connected-display discovery and Retina, 4K, 5K, 6K, and ultrawide classification
- Separate Fill or Fit wallpaper assignments for each display
- Persistent imports, favorites, categories, playback speeds, and display assignments
- Native macOS inspector, menu commands, keyboard shortcuts, and Reduce Motion support
- Apple Silicon-only release packaging and model tests

### Changed

- GitHub Actions builds are now manual to conserve macOS runner usage
- Wallpaper controls follow Apple’s macOS Human Interface Guidelines

## [0.1.0] - 2026-11-06

### Added

- Initial SwiftUI gallery prototype
- Local static image and animated video importing
- Seamless animated playback and speed controls
- Initial desktop wallpaper window engine


