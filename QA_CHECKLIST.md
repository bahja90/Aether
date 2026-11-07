# Aether Core Complete acceptance checklist

## 0.43 curated categories (local; native validation pending)

- Confirm 13 main category groups plus Unspecified in the sidebar/picker, without losing access to Library/Studio/History in short windows.
- Verify every reference genre is included in exactly one browsing group, including Cartoon under Anime & Animation, Pixel art under Art & Design, and Cyberpunk under Sci-Fi & Technology.
- Assign each browsing category to an import, relaunch and verify classification, grouped browsing and independent Static/Animated filtering.
- Import packs with specific Pixel art/Cartoon/CGI/MMD genres; verify their metadata survives saving/relaunch and exact genre search still finds them even though sidebar destinations are grouped.
- Load a copy of a 0.42 library containing Gaming, Other, Space and Minimal imports; confirm migration to Game, Unspecified, Sci-Fi and Abstract without lost UUIDs or files.
- Search both old and new category names, and import a publisher pack with canonical or legacy category metadata.
- Empty genres must show an honest empty state; a category label does not imply licensed artwork or MMD/3D format support.

## 0.42 responsive layout acceptance (physical Mac; pending)

- Resize the main window through 820 × 560, 1024 × 640, 1280 × 800, 1440 × 900 and larger sizes in **points**. Also test full screen and Split View where macOS allows it.
- Repeat with a Retina MacBook at default and More Space/Larger Text scaling, a 3840 × 2160 external display, and a rotated 2160 × 3840 display. Pixel resolution alone does not determine usable UI space.
- At each size, scroll Studio fully to both ends: no controls under the playback panel; Apply/Export remain visible and clickable. Expand the status list and repeat.
- Drag sidebar/inspector dividers in both directions; no word-by-word heading wrapping, horizontal overflow or unclickable details. Narrow windows present scrollable details as a sheet; Done/Escape dismisses it.
- Use very long wallpaper and display names, both video and static imports, portrait media, and Light/Dark/System themes.
- Visit Discover, all categories, Favorites, Library, Studio, Automation and each Settings tab. Check empty/error/loading states and keyboard/VoiceOver navigation.
- Native build/model tests and these layout-policy tests are necessary but do not replace screenshots and manual interaction checks at the sizes above.

## 0.42 library and onboarding acceptance (pending)

- Complete onboarding through Explore and Import Files; verify Back/Skip and keyboard navigation. Reset onboarding from Settings.
- Import several image/video files using the picker and by dropping files into the window; progress must clear after success and failure.
- Right-click to rename, favorite, reveal and trash an imported wallpaper; confirm the original outside Aether is untouched. Confirm Trash recovery in Finder.
- Clear preview cache without deleting any media. Reopen the app and verify metadata persists.
- With a backed-up test library only, corrupt Library.json and verify a recovery copy and visible recovery explanation; never perform this check on the sole copy of a real library.

## Expanded 0.42 acceptance (native execution pending)

- Review all 80 native capture PNGs from the approved workflow; compare requested/actual dimensions in complete.json. Check Studio top/bottom and its pinned Apply footer. Also test Settings, compact Details, VoiceOver, portrait and scaled physical displays manually.
- Import/categorize a wallpaper as Anime; relaunch, search and switch Static/Animated filters.
- Replace wallpapers on two displays, restore several history entries, verify rate/Fill/Fit/crop and disconnected-display behavior; clear history without deleting media. History does not freeze older scene edits.
- Select multiple large videos in Manage Storage; verify real sizes, active indicators, confirmation, partial failures, untouched original files and recoverability from Finder Trash.
- Inspect end/start loop frames, preview an unsaved range, stop preview, then save. Confirm draft preview alone never changes the desktop. Use a video with a visible discontinuity to verify the UI does not claim to repair it.
- Switch images rapidly with crossfade on/off; check at most one retiring surface per display and no stale windows after stop, sleep, display removal or quitting. Reduce Motion disables transitions. Videos currently cut directly.
- Check live CPU/resident-memory samples against Activity Monitor while animating, paused and idle. Separate decoder/GPU allocations are not included. Confirm periodic sampling cancels when the panel leaves the screen.
- Stack/reorder/disable/delete all procedural scene layer types, change intensity/speed, relaunch and apply to multiple displays. Check Metal rendering, bounded layer count and no jumps on pause/resume.
- Microphone is off on launch: test grant, deny, cancel pending request, explicit disable, hardware unplug/reconfiguration, sleep, pause, low power and quit. No audio files or uploads should be produced. Re-enable explicitly after suspension. System audio is not captured.
- With a controlled HTTPS host, test pack success, cancel, redirected HTTP, wrong size/hash, oversized streams, malformed manifests, duplicate IDs, corrupt media, network loss and disk-full. Check partial-import messaging and absence of executable/ZIP extraction. Metadata is not proof of rights.
- On the owner's signing Mac, run Developer ID/notarization helper with the audio-input entitlement, staple/assess, and test clean installation plus microphone permission before public distribution.

## Installation and lifecycle

- Apply a wallpaper, close the main window using both the red button and ⌘W, then click the Dock icon; verify the main window returns without resetting playback.
- Repeat close/reopen from the status menu, with Settings still visible, and with the main window minimized.
- Disable the menu-bar icon, close the main window, and verify the Dock still reopens it.
- Launch 0.40 on macOS 27.2 with existing preferences; verify sidebar/button input responds and memory stabilizes over five minutes.
- Open the native status menu repeatedly, apply artwork, switch quality, pause/resume, and hide/show it from Settings.
- Repeatedly toggle menu-bar visibility and switch System/Light/Dark themes; verify no crash or scene-update loop.
- Open Settings from the status panel and ⌘, with menu visibility both on and off.
- Launch on an M1-or-newer Mac running macOS 14 or newer.
- Complete, skip, and reset first-launch onboarding.
- Enable launch at login and verify restoration after signing out and back in.
- Quit normally and force-quit once; confirm diagnostics identify the unclean session.

## Library

- Sort by name, newest and resolution; relaunch and verify sort persistence.
- Search with leading/trailing spaces and verify title/category/collection matches.
- Import PNG, JPEG, HEIC, MP4, MOV, H.264, and HEVC assets.
- Restart and confirm all imports, names, categories, favorites, palettes, and speeds persist.
- Rename, recategorize, and delete an imported wallpaper.
- Verify storage totals and Show in Finder.
- Search by title, collection, and category.

## Displays and desktop behavior

- Test Fill crop anchors for static, video and Metal scenes; restart and verify per-display persistence.
- Switch to Fit and confirm the entire image is visible regardless of crop settings.
- Test 1080×1920, 1440×2560, 2160×3840 portrait modes and a mixed landscape/portrait setup.
- Rotate a connected monitor while a wallpaper is running; verify bounds, display label, Fit and Fill update.
- Verify portrait images stay uncropped in Fit, Fill crops landscape content predictably, and Metal/video previews follow orientation.
- Verify Finder, Dock and About show the packaged Aether logo after installing the new app.
- Test the built-in display alone and with a standard 4K external display.
- If available, test 5K/6K and ultrawide displays.
- Assign different wallpapers to separate displays using Fill and Fit.
- Connect, disconnect, rearrange, and change scaling while Aether is running.
- Verify behavior across Spaces, Mission Control, Stage Manager, desktop icon interaction, and screen locking.
- Restart Aether and the Mac and verify assignment restoration.

## Animated playback

- Put displays and the Mac to sleep, wake them, and verify restoration respects manual pause, battery and Low Power Mode.
- Verify serious thermal pressure pauses animation and recovery resumes only when other pause conditions clear.
- Switch from Efficient to Maximum and verify the decoder resolution limit clears.
- Disconnect a display, delete its wallpaper, reconnect it, and verify no stale assignment returns.
- Verify seamless loops at 0.25×, 0.5×, 1×, 1.5×, and 2×.
- Verify mute, manual pause, and resume from both the app and menu bar.
- Test Efficient, Balanced, and Maximum quality modes.
- Verify automatic pause on battery, in Low Power Mode, and for a full-screen app.
- Verify playback resumes only when every applicable pause condition clears.

## Wallpaper Studio

- Compare Fit and Fill against portrait, Retina and ultrawide display shapes.
- Save loop edits while the same wallpaper plays on two displays and confirm both update.
- Attempt to import an empty or damaged video and verify an error appears without a new library entry.
- Export a poster from a large video and verify the interface stays responsive.
- Enter Studio while gallery details are open and confirm no duplicate details panel appears.
- Resize Studio through 860 points of workspace width; verify the media selector changes layout and the editor remains usable with long filenames.
- Inspect static and animated imports and verify resolution, file size, duration, codec, audio, and warnings.
- Save a custom loop range, restart Aether, and confirm the loop persists.
- Verify custom loops remain seamless at 0.25×, 1×, and 2× playback.
- Export a poster frame and verify orientation, dimensions, and JPEG readability.
- Change display and Fill/Fit presentation, then apply from Studio.
- Apply all five bundled concepts directly, stop them, switch between them, and verify restoration after restarting.
- Add bundled artwork to a playlist and apply it through the menu bar.
- Toggle Still/Fog/Embers, adjust speed, restart, and verify saved effects restore.
- Verify scene effects pause under manual pause, battery, Low Power Mode, thermal pressure and Reduce Motion.
- Confirm Done remains reachable while details scroll, in both a sheet and the wide pane.

## Automation

- Test local day/night boundaries, midnight wrap and reconnect behavior.
- Close the main window across a day/night transition and verify automation still runs.
- Start/stop a playlist while day/night is enabled; verify profile resumption within 30 seconds.
- Manually change/stop wallpaper during a profile phase; verify it remains until the next transition.
- Create ordered and shuffled playlists.
- Test a one-minute rotation interval.
- Restart Aether with an active playlist and verify continuation.
- Create, disable, re-enable, and delete a daily schedule.
- Verify a schedule triggers at most once per day.

## Interface and accessibility

- Change theme, wallpaper colors, menu-bar visibility, preview animation and frame limit; relaunch and verify persistence.
- Turn restoration off, relaunch and verify no saved wallpaper starts; turn it on and relaunch again.
- Verify Efficient mode caps desktop scenes at 15 fps regardless of a higher configured limit.
- Remove a saved file outside Aether, relaunch and verify the recovery panel offers a replacement.
- Verify Retry on an unreadable file reports failure and selecting a bundled replacement applies to the intended display.
- Check per-display playback status, disconnected-display labels and Stop controls.
- Navigate Settings and the playback panel with keyboard and VoiceOver; confirm standard ⌘, opens Settings.
- Reset interface preferences; confirm library, assignments and login registration are retained.
- Resize the main window to minimum and large-display sizes.
- Open wallpaper details, drag its divider to both limits, and confirm center-column headings remain readable.
- Verify Favorite, display, presentation, motion, and imported-wallpaper controls accept pointer input in the details pane.
- Close wallpaper details with its close button, then select another card and confirm the pane reopens.
- Navigate categories, filters, cards, inspector controls, menus, and settings by keyboard.
- Test VoiceOver labels and focus order.
- Enable Reduce Motion and verify animated previews stop.
- Test light mode, dark mode, increased contrast, and larger text.
- Verify dynamic palettes preserve legibility.

## Release verification

- At the minimum window size, select artwork and verify the details sheet opens, scrolls, closes, and accepts clicks.
- Widen the gallery area beyond 940 points and confirm details move into the resizable pane; shrink it again and verify no controls clip.
- Verify large imported images and concept artwork stay inside their preview bounds.
- Confirm Settings displays version `0.41` and the expected build number.
- Confirm the binary reports only `arm64`.
- Confirm the privacy manifest is present.
- Export diagnostics and verify no wallpaper content or personal data appears.
