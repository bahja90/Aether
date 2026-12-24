# App lifecycle, UI and OS integration

Read [AGENTS.md](../../AGENTS.md) and [architecture](../ARCHITECTURE.md) first. Baseline and uncertainties are in the [audit](../CONTEXT_AUDIT.md).

## Purpose

SwiftUI browser, responsive inspector/sheet, Studio, automation, history and Settings share model objects. Closing the window keeps wallpaper/schedules running; Dock/menu reopen uses a coordinator. Status menu updates avoid SwiftUI scene rebuild loops.

## Key files and interfaces

Paths without a prefix below are under `Sources/Aether/Services/`: App/AetherApp.swift; Services/AppLifecycleDelegate.swift, MainWindowCoordinator.swift, StatusItemController.swift, LaunchAtLoginManager.swift, AudioReactiveMonitor.swift and LayoutCaptureRunner.swift; Models/AppPreferences.swift, AppLayout.swift; Views/.

App dependency injection; `MainWindowCoordinator.show`; `AudioReactiveMonitor.start/stop`; preference setters; views invoke library/engine/service methods.
- `Views/QuickControlsViews.swift`: undo toast, trial banner, Downloads toolbar panel and the global-shortcut recorder.
- `Services/HotKeyManager.swift`: system-wide shortcuts via Carbon `RegisterEventHotKey`. This is sandbox-safe and needs no Accessibility permission. Every combination must include ⌘, ⌥ or ⌃. Bindings are stored in `Aether.GlobalHotKeys.v1`.

## Dependencies

Depends on all feature services. LayoutCaptureRunner is opt-in test support, not normal product flow. Diagnostics records local events and a crash marker; Settings exports logs on user action.

## Design system and localization

`Views/AetherTheme.swift` defines spacing, radius and type tokens, `AetherBackground` (opaque base + bounded wallpaper tint), `PageHeader` and `AetherBadge`; new screens should use them rather than literal numbers. Wallpaper details include `DisplayMapPicker`, a miniature of the macOS display arrangement (`DisplayArrangement.layout`, using the optional `DisplayProfile.frame`), plus Apply to All Displays. UI text is localized in German and Arabic via `Resources/{de,ar}.lproj/Localizable.strings` (see [ADR 0007](../decisions/0007-localization-and-design-tokens.md)); add every new user-facing string to both files.

Keyboard: ⌘O import, ⌘F search, ⌘R refresh catalog, ⌘L favorite selection, ⇧⌘W close details, ⌘↩ apply to selected display, ⇧⌘↩ apply to all displays, ⌥⌘P pause/resume, ⌥⌘. stop all.

## Gotchas

Minimum main window is 820×420 points, not physical pixels, so it fits above the Dock on a MacBook set to "Larger Text" (960×600 is the shortest screen). Give sheets and fixed-size windows `.panelFrame(width:height:)` instead of `.frame(width:height:)`, and wrap the fields of a sheet without a fixed height in `.scrollsInShortPanel(reserving:)`; add each new one to `LayoutCaptureRunner.panels`, which `MacBookScreenTests` lays out for every MacBook screen. Keep Apply under Artist and gallery cards within available width. Keep appearance/preference notifications outside scene reconstruction. Audio opt-in requests OS permission and reduces samples to a transient clamped scalar; stopping must cancel late permission results.

## Change together

If changing layout, inspect Light/Dark, short/narrow windows and sheet/inline details, keyboard/VoiceOver and Reduce Motion. If changing menu visibility, check repeated preference writes and reopen reuse. If changing microphone or diagnostics, check entitlements/privacy strings and no unsolicited uploads. Use approved Monogram identity.

See the [testing matrix](../TESTING.md) for coverage and physical acceptance.

## 0.56 additions
- Sidebar: Community, plus artist pages (`SidebarSection.author`) opened from wallpaper details through `WallpaperLibrary.navigationRequest`.
- `WhatsNewView` appears when `Aether.LastSeenVersion` differs from the bundle version after onboarding. New installs record the version when onboarding finishes. It is hidden during layout or store captures.
- `NotificationService`: opt-in notifications for arrivals (computed in `acceptCatalog`) and for queue downloads finishing while the app is inactive.

## 0.62 additions

- **Settings:** `SettingsView` is a sidebar (`SettingsSection`: General, Playback, Displays, Shortcuts, Backup & Sync, Storage, About) of `SettingsCard`s on `AetherBackground`, tinted violet with no focus rings. `LivingSceneSettingsView` (Settings → Effects) and the unused `MenuBarView` were removed; the status-item menu (`StatusItemController`) is the only menu-bar menu.
- **Effects tab:** the only place for the clock, cursor trail, pointer light and, for videos, "Show on video wallpapers". `SceneLayerEditor` saves through `WallpaperEngine.wallpaperDidChange` so the desktop updates at once.
- **Gallery:** `SectionChips` uses `ChipScrollRow` (fades, arrow buttons, mouse-wheel sideways scrolling through `ChipScroller`), an All Categories menu and the sort menu (`LibrarySort` with `title`, new `popular`). Selecting several: the card's circle is a button in the badge corner, `WallpaperLibrary.toggleSelection(_:extendingRange:)` handles Shift-click ranges, ⌘A selects all shown.
- **Titles:** `HiddenWindowTitle` hides the title-bar text in the main and Settings windows; each page shows its own `PageHeader`.

## 0.63 additions

- `AetherControls.swift`: `AetherSegmented`, `AetherSlider` (keeps a system `Slider` for accessibility) and `PanelCloseButton`. Use these instead of system pickers and sliders so no blue accents appear.
- The Automation page is shown as Playlists; type names are unchanged.
- `PauseNoticeView` at the bottom of `ContentView` shows `AutomationManager.pauseNotice` (Resume, Dismiss, hides after 12 seconds).
- Large SwiftUI bodies must stay split into small views; the 0.62 type-check timeout came from one big gallery body.

## 0.63.1 additions

- `WallpaperPickerGrid` (picture grid with check circles, filter, search, Select All), `WallpaperThumbnailTile`, `SelectionCheck` and `SoftButtonStyle`. Use them instead of `List(selection:)`, which draws the system blue highlight.
- `WallpaperMediaView(stillThumbnail: true)` never builds the Metal preview; use it for grids and small thumbnails.
- `PreviewTexture.rgba(from:device:)` uploads downsampled previews to Metal as explicit RGBA. `MTKTextureLoader.newTexture(cgImage:)` swapped red and blue for ImageIO thumbnails.
- Tests run through Swift Package Manager (`swift test`, or Package.swift opened in Xcode). `AetherEngine.xcodeproj` has no test target: the tests import the module `Aether` and use SwiftPM resources, while the app target's module is `AetherEngine`.

## 0.63.3 additions

- `EffectMaskPainter` (sheet from `SceneLayerEditor`): paints a `SceneMask` with a soft brush over the picture.
- `SceneLayerEditor(authoring: true)` in Studio shows the artist-slider editor; elsewhere, offered sliders appear under "From the artist".
- `ClockDesignControls`: "Show my next calendar event", with the privacy note or the way to allow access.

## 0.64 additions

- `App/AppServices.swift` owns the long-lived objects and starts them once at launch (ADR 0013); `AetherApp` reads them from `AppServices.shared` and injects them as before. Don't start services from a window's `.task` again: macOS may reopen no window after a restart.
- Sidebar: Screen Saver page (`SidebarSection.screenSaver`, `ScreenSaverPage`) under Playlists since 0.64.2 (it was a Settings section in 0.64). Settings: "Temporary Files" shows the space used and one Free Up Space button that shows its progress and what it freed (`TemporaryFiles`, 0.64.9: depth maps, library card pictures and small copies of imports); no Diagnostics card (Report a Problem attaches anonymized diagnostics) and no Updates row.
- Launch: the main window always opens on Discover (`SidebarSection.launchSection`, 0.64.9); the page last open is not restored.
- Gallery cards: `WallpaperCard` reads the library, engine and displays and passes plain values to `WallpaperCardContent`, which is `Equatable` so SwiftUI redraws a card only when what it shows changes (0.64.9).
- Discover's heading shows `WallpaperLibrary.catalogProblem` only when new wallpapers can't be checked; there is no Download All button.
- Widget: the picture is content, not only `containerBackground`, so it survives macOS dimming widgets.


## 0.64.12 additions

- `Views/CommitTextField.swift`: `CommitTextField` for one-line names that are saved when editing ends (Return or a click elsewhere): it drops focus, trims to a limit, calls `onCommit` only when the value changed and shows a check-mark confirmation (also announced to VoiceOver). Escape restores the last confirmed value. The binding still follows each keystroke, so live previews keep working. Use it for name fields instead of a bare `TextField` with `onSubmit`.
- `EndEditingOnOutsideClick` (same file, installed in `AppLifecycleDelegate.applicationDidFinishLaunching`): a local mouse-down monitor that ends editing when a click lands outside the field being edited in that window. It never swallows the click.

## 0.64.13 additions

- `AetherBackground` drifts its two lights through `AuroraDriftLights` (an `NSViewRepresentable` with Core Animation `CAGradientLayer`s), not a SwiftUI repeat-forever animation, so an open window costs no per-frame layout. Static lights (Reduce Motion, `drifts == false`) stay plain SwiftUI circles.
- `SystemStateMonitor` assigns `@Published` values only on change; it is observed by the whole main window and Settings and refreshes every 3 seconds.
- Gallery cards have a default accessibility action that selects (or toggles while picking) instead of inheriting the first inner button's action.

## 0.64.14 additions

- `MainWindowCoordinator.setLaunchOpener`: `WallpaperCommands` hands the coordinator an `openWindow(id: "aether-main")` action when SwiftUI builds the menus at launch. The window's own opener (`MainWindowRegistration`) only exists once a window has been shown, so after a login launch with no window the Dock icon and the menu-bar "Open Aether" had nothing to open. `show()` now uses the window's opener, else the launch opener, and also brings back a showing or minimized `aether-main` window that never registered.
- Widget: the picture sits in an overlay on `Color.clear`, so it fills the widget without setting the layout's size. A scaled-to-fill `Image` in the `ZStack` made the stack as large as the picture, which pushed the title, buttons and status past the widget's edges. The status sits in a dark pill; the large widget uses regular-size buttons.

## 0.67 additions

- Settings → Playback → Sound for Effects replaces Microphone for Effects (`AudioInputSettingsView`): source, switch, status and how to allow it in System Settings.
- The Effects tab has Colors (`ColorLookEditor`) and the water rings switch. The menu bar has Saved Setups and names the active rule.
