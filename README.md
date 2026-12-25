# Aether Engine

A native macOS wallpaper engine for Apple Silicon, with static artwork, animated video, personal media imports and controls for each connected display.

**Requirements:** macOS 14 or later on Apple Silicon. For development, use Xcode 15.3 or later with the macOS SDK.

Website: [aetherart.app](https://aetherart.app) · Business and support: [contact@aetherart.app](mailto:contact@aetherart.app)

## Current version

**0.67.0 (90)**

Release candidate 1 of 0.67 (24 December 2026): what the best wallpaper apps have and Aether missed. Effects move with the sound the Mac plays, clicks on the desktop make water rings, every wallpaper can have other colors, apps can pause or change the wallpaper, and what all displays show can be saved as a setup ([ADR 0019](Docs/decisions/0019-release-0.67-sound-colors-rules.md)).

**0.66.1 (89)**, release candidate 2 of 0.66 (23 December 2026): 0.66.0 (88) made ready for the owner's new developer account. The download count for artists asks first, the privacy policy is linked in the app, the catalog inside the app is current, and one script changes the app's identity for the new account ([Docs/NEW_ACCOUNT.md](Docs/NEW_ACCOUNT.md)).

**0.66.0 (88)**, release candidate 1 of 0.66 (23 December 2026): the free wallpapers have the watermark inside the picture, and the originals without it are private. After Support This Art, Aether shows its server the purchase that Apple signed and downloads each wallpaper again without the watermark; a refund brings the marked copies back. Works with today's catalog too, and goes out together with the website change of the same day ([ADR 0017](Docs/decisions/0017-release-0.66-clean-wallpapers-for-supporters.md)).

**0.65.6 (87)**, release candidate 7 of 0.65 (23 December 2026): 0.65.5 (86) with the results of a full security check. Copies of Aether's own wallpapers can't be used to avoid Support This Art, pictures, videos, Scenes and backups from other people are checked more strictly before they are opened, and every future change is tested against the [security rules](Docs/SECURITY.md).

**0.65.5 (86)**, release candidate 6 of 0.65 (20 December 2026): 0.65.4 (85) with Discover as a front page. The All Wallpapers grid under Discover's rows is replaced by a Browse All Wallpapers card that opens a new All Wallpapers page with search, sort and filters, and every wallpaper grid now loads 60 cards at a time as you scroll, so the app stays quick as the catalog grows.

**0.65.4 (85)**, release candidate 5 of 0.65 (19 December 2026): 0.65.3 (84) with Next made instant. Next (menu bar, shortcut, widget, Shortcuts) changes every screen that shows a wallpaper in the same moment, the next wallpaper is decoded ahead of time, so a large picture or a video no longer holds the change up, and the widget changes together with the desktop.

**0.65.3 (84)**, release candidate 4 of 0.65 (19 December 2026, `develop` at `a369d66`, uploaded to App Store Connect, not submitted): 0.65.2 (83) with the fixes from Claude's two-display QA pass on the owner's Mac (built-in screen and a 27-inch 1440p 180 Hz monitor): closing and opening the laptop lid no longer leaves the laptop's wallpaper on the other screen or loses it afterwards, Aether's desktop widgets keep their picture and text while an app is in front, the status says how many connected displays show a wallpaper, and the screen saver picker works with VoiceOver. 0.65.2 (83) was resubmitted to App Review on 11 December 2026 (Waiting for Review, manual release).

- **Previous release candidate:** 0.64.16 (80), [as a ZIP](https://github.com/bahja90/Aether/archive/f658d652616e73a211cec8a81c2607d23683c4e7.zip) (commit `f658d65`), uploaded to App Store Connect on 9 December 2026 (not submitted). 0.64.15 (79) is on `main` (merge commit `2ec14fd`) until PR #51 brings 0.65.2 there. New work happens on `develop` ([release process](Docs/RELEASE_PROCESS.md)).
- **Archive:** open `AetherEngine.xcodeproj`, then Product → Archive → Distribute → App Store Connect. The owner's team is set for both targets (Aether Engine and AetherWidgets).
- **App Store:** not on the App Store yet. The app was removed from its first developer account on 21 December 2026 and will be submitted from the owner's own account. History: 0.54 (46) and every TestFlight build from 0.55 to 0.64.13 were rejected on 7 December 2026 under guideline 5.6. 0.64.15 (79) and the 0.65.0 (81) beta were rejected again under 5.6 on 11 December 2026; 0.65.2 (83) was rejected the same way on 21 December 2026. See [RELEASE_STATUS.md](RELEASE_STATUS.md) for the current state.

See [CHANGELOG.md](CHANGELOG.md) for every change and [VERSIONING.md](VERSIONING.md) for version and build rules.

## What's new in 0.67

- **Effects that move with your music:** the Sound Visualizer and every effect with "React to sound" can follow the sound your Mac plays: music, films, games. Turn it on in Settings → Playback → Sound for Effects (macOS 14.2 or later). Nothing is recorded, saved or sent.
- **Your colors:** give any wallpaper, still or video, one of ten new looks in its Effects tab, or set brightness, contrast, saturation, warmth and hue yourself. The file stays as it is.
- **Click the water:** a click on the empty desktop sends water rings across wallpapers with effects.
- **Rules for Apps:** while an app you choose is open or in front, Aether pauses, or shows another wallpaper or setup. Afterwards your wallpaper comes back.
- **Saved Setups:** save what all your displays show and bring it back with one click, from the Playlists page or the menu bar.

## What's new in 0.66

- **Your choice (0.66.1):** Aether counts a finished download for the artist only if you allow it, in the welcome or in Settings → General. The privacy policy is one click away in Settings and the Help menu.
- **Support This Art goes further:** the watermark is part of the free wallpapers, at the same resolution, a little away from the edges so the Dock and a MacBook's screen don't hide it. Supporters get the original of every wallpaper from Aether's own server. Wallpapers already on the Mac are downloaded again without the watermark after the purchase, the ones on your displays first. When the server can't be reached, the wallpaper keeps its watermark and Aether tries again by itself.
- **Privacy:** only supporters' purchase records are sent, to aetherart.app and only for this. Settings → About → Privacy, the purchase section and the privacy policy say so.

## What's new in 0.65

- **Release candidate 7 (0.65.6):** a security check of the whole app. Importing a copy of an Aether wallpaper opens the original from the gallery, a refund brings the watermark back everywhere, and test purchases don't count. Pictures are recognised by what they contain, oversized ones are refused, and videos can't load anything from the internet. A backup no longer changes your sharing, iCloud or login choices.
- **Release candidate 6 (0.65.5):** Discover shows the featured carousel and curated rows and ends with Browse All Wallpapers, which opens a page with every wallpaper, search and filters. Grids load page by page as you scroll instead of all at once.
- **Release candidate 5 (0.65.4):** Next feels instant. With two screens, both change in the same moment (before, Next changed only one of them), the next wallpaper is decoded ahead of time so even a 6K picture or a 4K video changes at once, and the widget's picture and title change together with the desktop instead of a second or two later.
- **Release candidate 4 (0.65.3):** with a second display, closing the laptop lid no longer leaves the laptop's wallpaper in a corner of the other screen, and opening it brings the laptop's live wallpaper and clock back. Desktop widgets keep the wallpaper's picture, title and buttons when an app is in front (before, they turned into a blank grey card on every screen). "Running on 2 displays" counts only the screens that are connected. VoiceOver can pick a screen saver or a playlist wallpaper in the picker.
- **Release candidate 3 (0.65.2):** fan art says what it is. The GTA VI, Elden Ring and Phantom Blade Zero wallpapers show "Fan art" and a line in Details naming the game and its owner ("Not made, approved or endorsed by …"), and the Elden Ring titles name their characters again. Settings → About → Privacy says that each finished download is counted anonymously for artists. A Linux check now fails if catalog art from a known game has no fan-art notice.
- **Release candidate 2 (0.65.1):** after Aether starts at login before Wi-Fi is up, it checks for new wallpapers again within minutes instead of 6 hours; "Paused for battery power" and the other pause reasons are translated.
- **Updates that look after themselves:** after an update, Aether refreshes its desktop widgets, keeps opening at login if you chose that, and carries over your wallpapers, playlists and settings. Saved data is upgraded in numbered steps that run once; a step that fails is tried again at the next launch. The widget never stays on the grey placeholder: without a wallpaper it shows "Open Aether".
- **No password prompt at launch:** the key for downloaded wallpapers is read only when one is first opened, from the data-protection keychain.
- **Smoother scrolling:** hovering a card no longer redraws the gallery, and Help → Measure Performance shows how smoothly you scrolled (frames on time, hitches, the display's refresh rate).
- **Arabic right to left,** and more of the app translated in every language.
- **Import Wallpaper Folder…** in the File menu adds the wallpapers in a folder, including videos placed straight in it.
- **Lighter still wallpapers,** a widget picture that follows Next at once, "Your import" on your own pictures, and the app reopens on the page you used last in a session.

## What's new in 0.64

- **Release candidate 2 (0.64.16):** after you buy Support This Art, the lock screen, login screen and macOS screen saver stay without the watermark when Aether starts again; a Scene you share no longer contains your clock greeting name or your file's original name.
- **App Review fix (0.64.15):** after Apple's guideline 5.6 rejection, the App Store build no longer contains the unused in-app update checker (Aether updates only through the App Store) or the screenshot, layout-capture and launch-check test modes that CI switched on with environment variables. Reviewers and customers always run the same app; those test modes stay in the SwiftPM build that CI uses.
- **Dock icon and widget fixes (0.64.14):** after a restart, when Aether starts at login without a window, clicking its Dock icon opens the window again (before, it only worked after force-quitting Aether). The desktop widget's title, Next and Pause/Resume buttons now fit inside the widget at every size, and its Paused / Now showing label stays readable over any picture.
- **Lighter with the window open (0.64.13):** the window's soft background lights drift without the app redrawing anything, and the app no longer redraws the whole window every 3 seconds, so idle processor use with the window open fell from 14% to 3.6%. Edited pictures get new small previews; VoiceOver opens a card's details instead of applying it; Settings → Storage says "Wallpapers on this Mac" and Manage Storage translates Animated and Static.
- **Entering a name (0.64.12):** after you type your name for the clock greeting (or your artist name in Studio), pressing Return or clicking anywhere else ends editing, so the cursor stops blinking, and a check mark says "Name saved". Escape puts back the previous name. This works for every text field in the app: a click outside one ends its editing.
- **Build fix (0.64.11):** the gallery cards' buttons called themselves instead of the library, so 0.64.10 did not build in Xcode.
- **For artists (0.64.10):** every finished download is counted anonymously (only the wallpaper's ID), and Help → Your Art (for Artists)… opens a page where artists see each submission's status and how many people download, keep and rate their work.
- **Opens on Discover, quicker Library (0.64.9):** Aether always opens on Discover; Free Up Space shows how much space temporary files use and what it freed; Library opens from small saved copies of your pictures; gallery cards redraw only when they change, so scrolling is smoother.
- **Walkthrough fixes (0.64.8):** Winter Picks and the moods match whole words (no more Vice City in winter, no fights under Calm), the Filters menu shows how many filters are on, Sort shows the current order, the Community page explains that artists' work appears after review, small cards of downloaded pictures load at once, History and Studio have proper titles, and the app's text uses one spelling and is translated everywhere.
- **Smooth gallery (0.64.7):** library card pictures are kept on disk after the first download and decoded at the card's size, so scrolling back shows them at once instead of downloading them again.
- **Clock keeps time while paused (0.64.5):** when the wallpaper pauses (on battery, covered, or by hand) the desktop clock still changes every minute.
- **Lighter and smoother (0.64.4):** still wallpapers are loaded at the size the display needs instead of the file's full size, the depth model leaves memory once a wallpaper's depth map is made, the effects shader is prepared once instead of on every change (which briefly froze the window), effect views keep two frame buffers instead of three, picture caches are smaller and the Featured video plays only while the pointer is over it.
- **Measure performance (0.64.3):** Help → Measure Performance records Aether's memory, processor use and how smoothly it draws for three minutes, with the window open and then with only the wallpaper running, and compares them with the targets (under 500 MB with the window, under 250 MB without, 95% of frames on time). Nothing is sent; the report is copied for you to paste.
- **A screen saver for each display:** the Screen Saver page in the sidebar (0.64.2; it was in Settings in 0.64) picks a different screen saver for every display, from your own wallpapers and the ones from the Aether website, separate from the desktop. Displays without one show their desktop wallpaper, as before. Since 0.64.4, choosing one switches the screen saver on, and the lock screen and macOS's own screen saver show it too (a video as a still picture).
- **Back right after a restart:** when Aether opens at login, your wallpapers, playlists, the menu-bar icon, shortcuts and the widget buttons start at once, even when macOS reopens no window.
- **A matching lock screen:** macOS shows its own desktop picture while the Mac restarts, after quitting, on the lock and login screens and in macOS's own screen saver. Aether now sets it to the wallpaper you chose: your own still images as they are, other wallpapers as a sharp copy at the display's size (up to 4K), with the watermark unless it was removed (Settings → Displays → macOS Desktop Picture). 0.64 used a blurred copy; 0.64.2 makes it clear at the owner's request.
- **Effects start at once:** the pointer trail and depth tilt start as soon as minimised or hidden windows uncover the desktop, without a click. The desktop widget keeps its picture when macOS dims widgets.
- **Find the right wallpaper (0.64.1):** Discover's Filters menu adds mood (calm, moody, bright, vivid, warm, cool), size and shape (4K, 5K, ultrawide, portrait) and artist; new rows show picks for the season (by tags, hemisphere-aware) and New This Week.
- **Popular, by what people keep (0.64.1):** Popular ranks by how many installations kept a wallpaper on screen for a day, then by ratings. Counted on this Mac and reported once, only with Share Anonymous Usage on (approved plan `Docs/plans/popular-by-keeps.md`).
- **Focus filters (0.64.1):** a Focus filter can resume playlists that paused because you chose a wallpaper yourself.
- **Clearer words:** no "R2", "catalog" or "Download All" in the gallery; Wallpaper → Check for New Wallpapers instead of a Refresh Catalog button; plainer error messages; one Free Up Space button; no developer readouts or update checker in Settings.

## What's new in 0.63

- **Automation is now Playlists, redesigned (0.63.1):** pick wallpapers by their pictures with check circles, search and Select All; open a playlist to see its pictures, drag to reorder, remove with ×, or add more any time (also in playlists that follow your favourites, where adding gives a heart and × takes it away, or switch them to a hand-picked list, 0.63.2); visible Edit and Delete buttons on each playlist instead of a "…" menu.
- **Your choice wins:** when you pick a wallpaper yourself, a running playlist or Time of Day pauses on that display, with a note and a Resume button (in the app, on the Playlists page and in the menu bar).
- **Details panel:** a clearly visible close button, and clicking empty space in the gallery closes the panel.
- **Aurora controls:** violet segmented controls and sliders replace the blue system ones.
- **Studio for artists (0.63.3):** paint where each effect shows, offer people named sliders for an effect's strength or speed, and export Scenes with a 6-second preview clip.
- **Sound visualiser (0.63.3):** a new effect: bars along the bottom that move with music from the microphone (Microphone for Effects must be on).
- **Calendar line (0.63.3):** the clock can show your next calendar event, read on this Mac only, after you allow calendar access.
- **Fixes (0.63.1):** previews with effects or depth no longer show orange wallpapers blue; preview sizes are reported correctly on Retina screens.
- **Smoother and lighter:** pictures load at the size they are shown, hover effects wait while you scroll, and the preview cache is cleared when the window closes.
- **Displays:** span one video across all displays in sync, let a display copy another, an intro video at login, and HDR video on displays that support it.
- **Full-screen apps** pause only the display they cover; quitting Aether restores the desktop cleanly.
- **Import from Wallpaper Engine:** File → Import from Wallpaper Engine brings in video wallpapers with their names; scene, web and app wallpapers are skipped because they contain code.

## What's new in 0.62

- **Artist, not Author:** every place that credited a wallpaper's maker now says Artist (0.62.1).
- **Effects apply instantly:** adding or changing an effect, the clock or depth updates the desktop straight away.
- **One clock, one place:** the clock is set up in any wallpaper's Effects tab and stays the same on every wallpaper; Scenes can show the artist's design until you choose Use My Clock.
- **No duplicate settings:** the Settings → Effects tab is gone, transitions are one choice, and repeated buttons were removed.
- **New Settings window:** a sidebar and glass cards that match the app, with Playback, Backup & Sync and Storage pages.
- **Automation redesign:** a 24-hour timeline of your day, playlist cards with their wallpapers, a playlist editor (reorder, remove, add, drag in from Discover) and draggable start times.
- **Browsing:** chips show when there are more (fades, arrows, mouse wheel, All Categories), sorting sits in the chip row with a new Popular order, and selecting several works with the circle, Shift-click and ⌘A.
- **Scenes collection:** only artists' Scenes and your own Studio work.
- **Maximum quality by default.**

## What's new in 0.61 (54)

- **Scenes:** share a picture or video together with its effects and clock as one `.aetherscene` file (Studio → Share as a Scene). Scenes contain only media and settings, never code, and every file is checked before use. Discover has a Scenes collection.
- **Effects:** seven new effects (Water Ripple, Heat Shimmer, Gentle Sway, Lightning, Colour Pulse, Soft Bloom, Vignette). Effects, the cursor trail and the pointer light also work over videos, and draw at 30 fps on battery.
- **Clock:** colours and gradients, an optional greeting, saved designs and a position for each display.
- **Changing wallpapers:** Fade, Slow Dissolve and Slide transitions; a display pauses while a window covers it; screen saver mode after a chosen idle time.
- **Time of day and Focus:** dawn and dusk wallpapers, and a wallpaper for each Focus.
- **Browsing:** featured carousel and collections, colour search, recent searches, keyboard navigation, select several wallpapers, drag a card onto a display, Quick Look with Space.
- **Library:** duplicate detection, backup and restore, optional iCloud sync, and a Now Showing widget with Next and Pause.
- **Help:** Help → Report a Problem with optional anonymised diagnostics, and Help → Measure Performance (0.64.3): three minutes of memory, processor use and smoothness against the targets, as a report to paste into a message.
- **Languages:** French, Spanish, Turkish and Japanese, alongside English, German and Arabic.

## Earlier versions

- **0.60 (53):** snow, rain, floating dust, fireflies and light rays; light that follows the pointer; shuffle that skips the last 10; Downloaded filter; menu-bar Favorites; fix for the white background band.
- **0.59 (52) and 0.58 (51):** the Aurora redesign and fixes from testing.
- **0.57 (49):** depth tilt for every still, the cursor trail and the desktop clock.
- **0.56 (48):** try a wallpaper for 15 seconds, undo, pause for a while, system-wide shortcuts, Community and Submit Your Art, resumable downloads.

Older versions are in [CHANGELOG.md](CHANGELOG.md).

## Current features

- Published remote catalog with a featured carousel, collections (Scenes, Top Rated, In Motion, Just Added), categories, tags, artists, favorites, search by name or colour, filters by mood, size and artist, seasonal picks and New This Week, sorting (Newest, Popular by what people keep, Top Rated, Name, Resolution) and wallpaper history.
- Static and animated wallpaper downloads with progress, HTTPS size bounds and SHA-256 checks; downloaded content is kept for offline use.
- Local image and video imports, file drops and folders of video wallpapers (File → Import Wallpaper Folder…), with duplicate detection. Originals are preserved; imported copies live in Aether's library.
- Studio: file check, loop trimming, poster export, effects and clock design with a live preview, and export as an `.aetherscene` Scene with an optional 6-second preview clip.
- Living Scenes: depth tilt for stills, 15 Metal effects (including a sound visualizer), effect areas painted in Studio, sliders artists offer with their Scenes (particles, light and picture effects), the cursor trail, light that follows the pointer and one desktop clock with styles, colours, a greeting with your name (confirmed with a check mark when entered), an optional next-calendar-event line, presets and a position per display, all set in a wallpaper's Effects tab and shown on the desktop as you change them. Effects work over still and video wallpapers.
- Native AVFoundation video playback with looping and speeds from 0.5× to 2×.
- Per-display assignments, Fill/Fit, crop positioning (starting from an artwork's focus point when it has one), Span Across Displays for pictures and videos, a display that copies another, Apply to All Displays, an intro video at login, HDR video and a display-arrangement map.
- Transitions between wallpapers; pausing on battery, Low Power Mode, a full-screen app (only on its display), when a window covers the desktop, or for a chosen time.
- A screen saver per display (Screen Saver page in the sidebar), chosen separately from the desktop.
- The macOS desktop picture follows Aether (your own stills as they are, other wallpapers as a sharp copy with the watermark unless removed), so restarts match; while the Mac is locked or shows macOS's screen saver, displays with a screen saver of their own show it there.
- Playlists page: playlists picked by their pictures, with an editor to reorder by dragging, remove, add any time or drag in from Discover, shuffle, Minutes/Hours/Days intervals, schedules, dawn/day/dusk/night wallpapers on a draggable 24-hour timeline, and a Focus filter. Choosing a wallpaper yourself pauses them on that display until you resume.
- Menu-bar controls, system-wide shortcuts, Apple Shortcuts and Siri, a Now Showing widget (small, medium and large, with Next and Pause/Resume), Quick Look, launch at login and restored assignments.
- Backup and restore to a file; optional iCloud sync of favorites, playlists and effect settings.
- System, Light and Dark appearance, optional wallpaper-derived interface colors and Reduce Motion support.
- English, German, Arabic, French, Spanish, Turkish and Japanese.
- Five-star ratings, private reports, Community artists, Submit Your Art and an artist page on the website (Help → Your Art) where artists follow their submissions, downloads, keeps and ratings. Personal imports have no community controls.
- StoreKit Support This Art one-time purchase, Restore Purchases and watermark removal for Aether wallpapers.
- Files from other people (pictures, videos, Scenes, backups) are checked by content and size before they are opened; Scenes never contain code.
- Fan art of games labelled openly ("Fan art" and the work's owner in Details).
- Anonymous download counts for artists (the wallpaper's ID only, stated in Settings → About → Privacy), optional usage sharing (off by default), deletion of community data, Help → Report a Problem, storage management and recoverable deletion.
- Effects that react to sound: the sound the Mac plays (macOS 14.2 or later) or the microphone, both off until you turn one on. Audio is never recorded or uploaded.
- Colors per wallpaper: ten looks and sliders for brightness, contrast, saturation, warmth and hue, on stills and videos.
- Water rings when you click the empty desktop.
- Rules for apps (pause, or show a wallpaper or setup) and saved setups for all displays.

Playback uses original video frames rather than frame interpolation.

## Video compatibility

Imports inspect actual media rather than relying only on filename extensions. Aether first tries native decoding, then an AVFoundation MP4 playback copy when needed. Unsupported, damaged or protected media produces a recoverable error while preserving the original and active wallpaper.

Aether starts no external decoder. Universal video-format support is not claimed; see [Packaging/VIDEO_COMPATIBILITY.md](Packaging/VIDEO_COMPATIBILITY.md).

## Build and run

1. Open `Package.swift` in Xcode.
2. Select the `Aether` scheme and **My Mac** destination.
3. Run the app, then use **Import Wallpaper** for personal media or browse the published catalog.

For the App Store target, open `AetherEngine.xcodeproj` and select the `AetherEngine` scheme.

On a Mac with Xcode configured:

```sh
python3 Packaging/release-version.py --check
swift test
swift build --configuration release --arch arm64
```

Settings are available through Aether → Settings (⌘,). Closing the main window keeps wallpapers and schedules running. Use the Dock or menu-bar Open Aether action to return; Quit Aether exits the app.

## Validation and release status

0.61 (54) passed one macOS check on 3 December 2026 (Actions run 47128959879): 165 Swift tests, the App Store compile with the widget extension, the launch smoke test and the 80 light and dark layout captures. Captures use isolated fixture media and do not certify every physical display, scaling mode or playback format.

The minimum main window is 820 × 420 macOS points, and sheets get shorter on small screens, so Aether fits every MacBook screen setting from 960 × 600 points up. Gallery columns adapt to width; details use a sheet when an inline inspector would squeeze the browser.

App Store Connect state (versions in review, in-app purchase, privacy label) is recorded in [RELEASE_STATUS.md](RELEASE_STATUS.md#app-store-connect-status).

Physical Apple Silicon acceptance, production signing/distribution, content-rights evidence, App Store privacy/purchase checks and final Monogram collateral remain tracked in [RELEASE_CHECKLIST.md](RELEASE_CHECKLIST.md). How releases are made now: [Docs/RELEASE_PROCESS.md](Docs/RELEASE_PROCESS.md) and the [ship checklist](Docs/SHIP_CHECKLIST.md). Completing a test build does not submit or release the app through Apple.

## Project workflow

Read [AGENTS.md](AGENTS.md) before starting a development task. It is the source of truth for owner approval, branch/PR review, CI and release permissions, documentation updates, data protection, versioning and Aether Monogram rules. Start with [architecture](Docs/ARCHITECTURE.md), the relevant [module](Docs/modules/app-ui.md) and [testing](Docs/TESTING.md); see [context audit](Docs/CONTEXT_AUDIT.md) for discrepancies in historical release documents.

Interface guidance is in [DESIGN_GUIDELINES.md](DESIGN_GUIDELINES.md), category mappings in [CATEGORIES.md](CATEGORIES.md), and the release candidate test list in [QA_CHECKLIST.md](QA_CHECKLIST.md).


## Catalog title update — 16 November 2026

Six character-specific display titles have been changed to neutral descriptive titles in both catalog source copies. See [Content/TITLE_RENAMES.md](Content/TITLE_RENAMES.md) for the exact stable-ID mapping. Asset URLs, original files, checksums, provenance and collection attribution are retained. This is a metadata update, not an artwork redesign or a content-rights clearance. The App Store content-rights declaration remains unresolved; do not use these renames as evidence that existing character likenesses are original or licensed.

The live app reads the public R2 catalog. The renamed titles become live only after the matching catalog.json is published to R2; changing GitHub alone does not update that object. No Apple upload or submission is included.

## Creator rights and moderation

The public [copyright policy](https://aetherart.app/copyright.html) and [content terms](https://aetherart.app/content-terms.html) explain the reporting and manual contribution workflow. The existing Report action includes Copyright or ownership, with private admin review. See [Docs/CONTENT_RIGHTS_WORKFLOW.md](Docs/CONTENT_RIGHTS_WORKFLOW.md), [Docs/CREATOR_PERMISSION_TEMPLATE.md](Docs/CREATOR_PERMISSION_TEMPLATE.md) and [Content/rights-review.json](Content/rights-review.json).

The register records the publisher's AI-generation statement and pending review for each stable content ID; it does not mark existing material licensed or cleared. Keep creator/generation provenance intact and complete the evidence review before making the App Store Content Rights declaration. This documentation update does not change the app binary, catalog publication or Apple submission state.

