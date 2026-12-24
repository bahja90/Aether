import AppKit
import AVFoundation
import SwiftUI
import UniformTypeIdentifiers

struct SettingsView: View {
    @EnvironmentObject private var preferences: AppPreferences
    @EnvironmentObject private var engine: WallpaperEngine
    @EnvironmentObject private var displays: DisplayManager
    @EnvironmentObject private var library: WallpaperLibrary
    @EnvironmentObject private var system: SystemStateMonitor
    @EnvironmentObject private var launchAtLogin: LaunchAtLoginManager
    @EnvironmentObject private var automation: AutomationManager
    @ObservedObject private var cloud = CloudSyncService.shared
    @ObservedObject private var hotKeys = HotKeyManager.shared
    @ObservedObject private var notifications = NotificationService.shared
    @State private var backupMessage: String?
    @State private var pendingRestore: Data?
    @State private var restoreSummary = ""
    @State private var restoredNeedsRestart = false
    @AppStorage("Aether.CompletedOnboarding") private var completedOnboarding = false
    @State private var confirmingReset = false
    @State private var showingStorage = false

    @State private var section: SettingsSection = .general

    var body: some View {
        HStack(spacing: 0) {
            VStack(alignment: .leading, spacing: 3) {
                ForEach(SettingsSection.allCases) { item in
                    SidebarNavButton(title: item.title, icon: item.icon, isOn: section == item) { section = item }
                }
                Spacer(minLength: 0)
            }
            .padding(10)
            .frame(width: 210)
            .frame(maxHeight: .infinity, alignment: .top)
            .glassPanel(radius: 0)

            ScrollView {
                VStack(alignment: .leading, spacing: 18) {
                    PageHeader(section.title, subtitle: section.subtitle)
                        .padding(.bottom, 4)
                    page
                }
                .padding(24)
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            .id(section)
        }
        .panelFrame(width: 820, height: 600, chrome: AppLayout.windowChrome)
        .background(AetherBackground(palette: [AetherTheme.violet, AetherTheme.orchid], drifts: false))
        .background(WindowAppearance(appearance: preferences.appearance))
        .background(HiddenWindowTitle())
        .tint(AetherTheme.violet)
        .focusEffectDisabled()
        .navigationTitle(section.title)
        .sheet(isPresented: $showingStorage) { StorageManagerView() }
        .onAppear { launchAtLogin.refresh() }
        .onChange(of: preferences.sceneFPS) { _, fps in engine.setSceneFrameLimit(fps) }
        .onChange(of: engine.pauseOnBattery) { _, _ in engine.updatePlaybackPolicy(system: system) }
        .onChange(of: engine.pauseForFullScreenApps) { _, _ in engine.updatePlaybackPolicy(system: system) }
        .confirmationDialog("Reset appearance and startup preferences?", isPresented: $confirmingReset) {
            Button("Reset Preferences") { preferences.resetInterfacePreferences() }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("Your library, display assignments, login registration and playback quality settings are preserved.")
        }
        .alert("Backup", isPresented: Binding(
            get: { backupMessage != nil }, set: { if !$0 { backupMessage = nil } }
        )) {
            if restoredNeedsRestart {
                Button("Quit Aether") { NSApp.terminate(nil) }
                Button("Later", role: .cancel) { restoredNeedsRestart = false }
            } else {
                Button("OK", role: .cancel) {}
            }
        } message: { Text(backupMessage ?? "") }
        .confirmationDialog("Restore this backup?", isPresented: Binding(
            get: { pendingRestore != nil }, set: { if !$0 { pendingRestore = nil } }
        ), titleVisibility: .visible) {
            Button("Restore") { restorePending() }
            Button("Cancel", role: .cancel) { pendingRestore = nil }
        } message: { Text(restoreSummary) }
        .alert("Launch at Login", isPresented: Binding(
            get: { launchAtLogin.errorMessage != nil },
            set: { if !$0 { launchAtLogin.errorMessage = nil } }
        )) {
            Button("OK", role: .cancel) { launchAtLogin.errorMessage = nil }
        } message: {
            Text(launchAtLogin.errorMessage ?? "The setting could not be changed.")
        }
    }

    @ViewBuilder private var page: some View {
        switch section {
        case .general: general
        case .playback: playback
        case .displays: displaySettings
        case .shortcuts: shortcutSettings
        case .backup: backupSettings
        case .storage: storage
        case .about: about
        }
    }

    // MARK: General

    @ViewBuilder private var general: some View {
        SettingsCard("Startup") {
            Toggle("Launch Aether Engine at login", isOn: Binding(
                get: { launchAtLogin.isEnabled },
                set: { launchAtLogin.setEnabled($0) }
            ))
            if launchAtLogin.needsApproval {
                // Shown when macOS waits for approval, for example after an update (0.65).
                HStack(alignment: .firstTextBaseline) {
                    SettingsNote("macOS needs your approval before Aether Engine can open at login.")
                    Button("Open Login Items…") { launchAtLogin.openLoginItemsSettings() }
                }
            }
            Toggle("Restore wallpapers when Aether Engine opens", isOn: $preferences.restoreOnLaunch)
            Toggle("Show the menu-bar icon", isOn: $preferences.showMenuBar)
            Picker("Intro at login", selection: $engine.introWallpaperID) {
                Text("None").tag(UUID?.none)
                ForEach(library.wallpapers.filter { $0.kind == .animated && $0.playableURL != nil }) { wallpaper in
                    Text(AppLayout.menuTitle(wallpaper.title)).tag(UUID?.some(wallpaper.id))
                }
            }
            .fixedSize()
            .disabled(!launchAtLogin.isEnabled)
            SettingsNote(launchAtLogin.isEnabled
                ? "Plays once on every display when Aether Engine starts at login, then your wallpapers return."
                : "Turn on “Launch Aether Engine at login” to choose an intro video.")
            SettingsNote("Closing the window keeps wallpapers running. Quit Aether Engine from its app menu to exit.")
            Button("Show Welcome Again") { completedOnboarding = false }
        }
        SettingsCard("Appearance") {
            Picker("Theme", selection: $preferences.appearance) {
                ForEach(AppAppearance.allCases) { appearance in Text(LocalizedStringKey(appearance.rawValue)).tag(appearance) }
            }
            .fixedSize()
            SettingsNote("System follows macOS, including scheduled light and dark changes.")
            Toggle("Use wallpaper colors in the interface", isOn: $preferences.useWallpaperColors)
            Button("Reset Appearance and Startup Preferences…") { confirmingReset = true }
        }
        SettingsCard("Notifications") {
            Toggle("Tell me when new wallpapers arrive", isOn: $notifications.notifyNewWallpapers)
            Toggle("Tell me when downloads finish in the background", isOn: $notifications.notifyDownloads)
            if notifications.permissionDenied {
                Text("Notifications are turned off for Aether Engine in System Settings → Notifications.")
                    .font(.caption).foregroundStyle(.orange)
            }
        }
        SettingsCard("Support This Art") { PurchaseControls() }
        SettingsCard("Community and Privacy") { CommunityPrivacyControls() }
    }

    // MARK: Playback

    @ViewBuilder private var playback: some View {
        SettingsCard("Quality") {
            Picker("Playback quality", selection: $engine.performanceMode) {
                ForEach(PerformanceMode.allCases) { mode in Text(LocalizedStringKey(mode.rawValue)).tag(mode) }
            }
            .fixedSize()
            Text(engine.performanceMode.description).font(.caption).foregroundStyle(.secondary)
            Toggle("Animate previews in the app", isOn: $preferences.animatePreviews)
            Toggle("Mute wallpaper audio", isOn: $engine.isMuted)
        }
        SettingsCard("Changing Wallpapers") {
            Picker("Transition", selection: transitionBinding) {
                Text("None").tag(Optional<WallpaperTransition>.none)
                ForEach(WallpaperTransition.allCases) { style in
                    Text(LocalizedStringKey(style.rawValue)).tag(Optional(style))
                }
            }
            .fixedSize()
            SettingsNote("Used for playlists, schedules and every change you make. Skipped when Reduce Motion is on.")
        }
        SettingsCard("Saving Energy") {
            Toggle("Pause animated wallpapers on battery", isOn: $engine.pauseOnBattery)
            Toggle("Pause when another app is full screen", isOn: $engine.pauseForFullScreenApps)
            Toggle("Pause a display while windows cover all of it", isOn: $engine.pauseWhenCovered)
            Toggle("Draw effects at 30 fps on battery", isOn: livingBinding(\.lowerFrameRateOnBattery))
            SettingsNote("Animation also pauses during display sleep and serious thermal pressure.")
        }
        SettingsCard("Right Now") {
            EnergyOverview()
        }
        SettingsCard("Sound for Effects") { AudioInputSettingsView() }
    }

    private var transitionBinding: Binding<WallpaperTransition?> {
        Binding(
            get: { engine.crossfadeEnabled ? engine.transitionStyle : nil },
            set: { value in
                engine.crossfadeEnabled = value != nil
                if let value { engine.transitionStyle = value }
            }
        )
    }

    private func livingBinding<T>(_ key: WritableKeyPath<LivingSceneSettings, T>) -> Binding<T> {
        Binding(
            get: { engine.livingScene[keyPath: key] },
            set: { value in
                var settings = engine.livingScene
                settings[keyPath: key] = value
                engine.setLivingScene(settings, library: library, displayManager: displays)
            }
        )
    }

    // MARK: Displays

    @ViewBuilder private var displaySettings: some View {
        SettingsCard("Connected Displays") {
            if displays.displays.isEmpty { Text("No displays detected").foregroundStyle(.secondary) }
            ForEach(displays.displays) { display in
                HStack(alignment: .top) {
                    VStack(alignment: .leading, spacing: 3) {
                        Text(display.name).font(.headline)
                        Text(display.resolutionLabel + (display.maximumFramesPerSecond.map { " · " + String(localized: "up to \($0) Hz") } ?? ""))
                            .font(.caption).foregroundStyle(.secondary)
                        if let assignment = engine.assignments[display.id] {
                            Text(library.wallpaper(id: assignment.wallpaperID)?.title ?? String(localized: "Unavailable wallpaper"))
                                .font(.callout)
                        } else {
                            Text("No wallpaper").font(.callout).foregroundStyle(.secondary)
                        }
                    }
                    Spacer()
                    VStack(alignment: .trailing, spacing: 8) {
                        if engine.assignments[display.id] != nil {
                            Button("Stop on This Display") { engine.stopWallpaper(on: display.id) }
                        }
                        let choices = engine.mirrorChoices(for: display.id, among: displays.displays)
                        if !choices.isEmpty || engine.mirrorSources[display.id] != nil {
                            Picker("Copy of", selection: Binding(
                                get: { engine.mirrorSources[display.id] ?? "" },
                                set: { engine.setMirror(display.id, source: $0.isEmpty ? nil : $0,
                                                        library: library, displayManager: displays) })) {
                                Text("Its own wallpaper").tag("")
                                ForEach(choices) { source in Text(source.name).tag(source.id) }
                                if let current = engine.mirrorSources[display.id],
                                   !choices.contains(where: { $0.id == current }) {
                                    Text(displays.profile(for: current)?.name ?? String(localized: "Disconnected display")).tag(current)
                                }
                            }
                            .fixedSize()
                            .help("Show the same wallpaper as another display and follow its changes")
                        }
                    }
                }
                if display.id != displays.displays.last?.id { Divider() }
            }
        }
        SettingsCard("HDR Video") {
            if AVPlayer.eligibleForHDRPlayback {
                Text("HDR videos play with their full brightness range on displays that support it.").font(.callout)
            } else {
                Text("This Mac or its displays can’t play HDR video; HDR wallpapers play in standard range.").font(.callout)
            }
        }
        SettingsCard("New Displays") {
            Toggle("Give newly connected displays the main display’s wallpaper", isOn: $engine.mirrorToNewDisplays)
        }
        SettingsCard("macOS Desktop Picture") {
            Toggle("Match the macOS desktop picture to Aether", isOn: $engine.syncSystemDesktop)
            SettingsNote("When Aether isn’t drawing your desktop – while your Mac restarts, after quitting, on the lock and login screens and in macOS’s own screen saver – macOS shows its own desktop picture. Aether sets it to the wallpaper you chose, with the watermark if it hasn’t been removed.")
        }
    }

    // MARK: Shortcuts

    @ViewBuilder private var shortcutSettings: some View {
        SettingsCard {
            Toggle("Use keyboard shortcuts everywhere", isOn: $hotKeys.isEnabled)
            SettingsNote("These work even when Aether Engine is in the background. Click a shortcut, then press a new combination with ⌘, ⌥ or ⌃. Press Esc to cancel.")
        }
        SettingsCard("Shortcuts") {
            ForEach(HotKeyManager.Action.allCases) { action in ShortcutRecorder(action: action) }
            Button("Restore Defaults") { hotKeys.resetToDefaults() }
        }
        .disabled(!hotKeys.isEnabled)
        SettingsCard("In the App") {
            Text("⌘O  Import wallpapers\nSpace  Quick Look the focused wallpaper\n←→↑↓  Move between wallpapers\n⌘Y  Quick Look the open wallpaper\n⌘F  Search the gallery\n⌘R  Check for new wallpapers\n⌘L  Add or remove favorite\n⌘A  Select all shown wallpapers while selecting\n⌘↩  Apply to the selected display\n⇧⌘↩  Apply to all displays\n⌘,  Open Settings\n⌥⌘P  Pause or resume animation\n⌥⌘.  Stop all wallpapers")
                .font(.callout).textSelection(.enabled)
        }
    }

    // MARK: Backup & Sync

    @ViewBuilder private var backupSettings: some View {
        SettingsCard("iCloud") {
            Toggle("Sync favorites, playlists and effects with iCloud", isOn: $cloud.isEnabled)
            LabeledContent("Status", value: cloud.status)
            if let last = cloud.lastSync {
                LabeledContent("Last synced", value: last.formatted(date: .abbreviated, time: .shortened))
            }
            SettingsNote("Uses your iCloud account; there is no Aether account. Wallpaper files and per-display settings stay on each Mac.")
        }
        SettingsCard("Backup File") {
            HStack {
                Button("Back Up Settings…") { backUp() }
                    .buttonStyle(RibbonButtonStyle(compact: true))
                Button("Restore from Backup…") { chooseBackup() }
            }
            SettingsNote("A backup holds your favorites, effects, clock, playlists, schedules and preferences, not the wallpaper files.")
        }
    }

    // MARK: Storage

    @ViewBuilder private var storage: some View {
        SettingsCard("Wallpaper Library") {
            LabeledContent("Wallpapers on this Mac", value: "\(library.wallpapers.filter { $0.sourceURL != nil }.count)")
            LabeledContent("Storage used", value: ByteCountFormatter.string(fromByteCount: library.libraryStorageBytes, countStyle: .file))
            Button("Manage Storage…") { showingStorage = true }
                .buttonStyle(RibbonButtonStyle(compact: true))
            Toggle("Remove Aether wallpapers not used for 30 days", isOn: $preferences.autoCleanDownloads)
                .help("Runs when Aether opens. Never removes your own imports, favorites, or wallpapers that are showing or in a playlist. Removed Aether wallpapers can be downloaded again.")
        }
        SettingsCard("Temporary Files") { TemporaryFilesControls() }
    }

    // MARK: About

    @ViewBuilder private var about: some View {
        SettingsCard {
            HStack(spacing: 14) {
                Image(nsImage: NSApp.applicationIconImage).resizable().scaledToFit()
                    .frame(width: 56, height: 56).accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 3) {
                    Text("Aether Engine").font(.title2.bold())
                    Text("Your desktop, reimagined.").foregroundStyle(.secondary)
                }
            }
            LabeledContent("Version", value: version)
            LabeledContent("Requires", value: String(localized: "macOS 14 on Apple Silicon"))
        }
        SettingsCard("Privacy") {
            Text("Your library, preferences and diagnostics stay on this Mac unless you turn on iCloud sync, which stores favorites, playlists and effect settings in your own iCloud account. No app account is required. Ratings and reports are sent only when you choose to send them. Optional usage sharing (active days and completed wallpaper downloads) is off by default. Purchases and restoration use Apple’s App Store. Downloading wallpapers contacts Aether’s servers. Optional sound input for effects (this Mac’s sound or the microphone) is processed on this Mac as loudness and eight sound levels, never recorded or uploaded. Optional calendar access reads only the time and title of your next event, on this Mac.")
                .foregroundStyle(.secondary)
            Text("If “Count my downloads for artists” is on, Aether tells its server which wallpaper finished downloading. Only the wallpaper is sent, never an identifier for you or your Mac. You can change this in Settings → General.")
                .foregroundStyle(.secondary)
            Text("When you’ve bought Support This Art, Aether sends the purchase record signed by Apple to aetherart.app, which checks it before it sends a wallpaper without the watermark. It contains no name, email address or payment details.")
                .foregroundStyle(.secondary)
            Link("Privacy Policy", destination: AetherLinks.privacyPolicy).aetherLink()
        }
        SettingsCard("Acknowledgements") {
            Text("The 3D depth effect uses Depth Anything V2 Small (Lihe Yang et al.), in Apple’s Core ML conversion, under the Apache License 2.0. It runs only on this Mac.")
                .font(.callout).foregroundStyle(.secondary)
            Link("Apache License 2.0", destination: URL(string: "https://www.apache.org/licenses/LICENSE-2.0")!)
                .aetherLink()
        }
    }

    private var version: String {
        let marketing = Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "Development"
        let build = Bundle.main.object(forInfoDictionaryKey: "CFBundleVersion") as? String ?? "Local"
        return "\(marketing) (\(build))"
    }

    private func backUp() {
        do {
            let data = try BackupService.makeBackup(library: library, automation: automation)
            let panel = NSSavePanel()
            panel.allowedContentTypes = [UTType(filenameExtension: BackupService.fileExtension) ?? .propertyList]
            panel.nameFieldStringValue = "Aether Backup \(Date().formatted(.iso8601.year().month().day())).\(BackupService.fileExtension)"
            guard panel.runModal() == .OK, let url = panel.url else { return }
            try data.write(to: url, options: .atomic)
            restoredNeedsRestart = false
            backupMessage = String(localized: "Backup saved. Keep it somewhere safe, such as iCloud Drive.")
        } catch {
            restoredNeedsRestart = false
            backupMessage = error.localizedDescription
        }
    }

    private func chooseBackup() {
        let panel = NSOpenPanel()
        panel.allowedContentTypes = [UTType(filenameExtension: BackupService.fileExtension) ?? .propertyList, .propertyList]
        panel.allowsMultipleSelection = false
        guard panel.runModal() == .OK, let url = panel.url else { return }
        do {
            let data = try BackupService.read(url)
            let summary = try BackupService.summary(of: data)
            restoreSummary = String(localized: "\(summary.favorites) favorites, \(summary.playlists) playlists and \(summary.settings) settings will replace the current ones on this Mac.")
            pendingRestore = data
        } catch {
            restoredNeedsRestart = false
            backupMessage = error.localizedDescription
        }
    }

    private func restorePending() {
        guard let data = pendingRestore else { return }
        pendingRestore = nil
        do {
            try BackupService.restore(data, library: library, automation: automation, engine: engine, displays: displays)
            restoredNeedsRestart = true
            backupMessage = String(localized: "Restored. Quit and reopen Aether to finish applying every preference.")
        } catch {
            restoredNeedsRestart = false
            backupMessage = error.localizedDescription
        }
    }
}



/// The Settings sidebar, most used first.
enum SettingsSection: String, CaseIterable, Identifiable {
    case general, playback, displays, shortcuts, backup, storage, about
    var id: Self { self }

    var title: LocalizedStringKey {
        switch self {
        case .general: "General"
        case .playback: "Playback"
        case .displays: "Displays"
        case .shortcuts: "Shortcuts"
        case .backup: "Backup & Sync"
        case .storage: "Storage"
        case .about: "About"
        }
    }

    var subtitle: LocalizedStringKey {
        switch self {
        case .general: "Startup, appearance, notifications and your purchase."
        case .playback: "Quality, transitions and saving energy."
        case .displays: "What each display shows, and what new displays get."
        case .shortcuts: "Keys that work from any app."
        case .backup: "Keep your favorites, playlists and effects safe."
        case .storage: "Space used by wallpapers, caches and logs."
        case .about: "Version, privacy and acknowledgements."
        }
    }

    var icon: String {
        switch self {
        case .general: "gearshape"
        case .playback: "play.rectangle"
        case .displays: "display.2"
        case .shortcuts: "command"
        case .backup: "icloud"
        case .storage: "internaldrive"
        case .about: "info.circle"
        }
    }
}

/// One glass card in Settings. Switches inside use the Aurora style.
struct SettingsCard<Content: View>: View {
    let title: LocalizedStringKey?
    @ViewBuilder var content: () -> Content

    init(_ title: LocalizedStringKey? = nil, @ViewBuilder content: @escaping () -> Content) {
        self.title = title
        self.content = content
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            if let title {
                Text(title).font(.headline).accessibilityAddTraits(.isHeader)
            }
            VStack(alignment: .leading, spacing: 12) { content() }
                .toggleStyle(AuroraToggleStyle())
                .padding(16)
                .frame(maxWidth: .infinity, alignment: .leading)
                .glassPanel(radius: 14)
        }
    }
}

/// Small secondary explanation under a setting.
struct SettingsNote: View {
    let text: LocalizedStringKey
    init(_ text: LocalizedStringKey) { self.text = text }
    var body: some View {
        Text(text).font(.caption).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
    }
}

/// Settings → Playback → Right Now: what each display is doing and why.
private struct EnergyOverview: View {
    @EnvironmentObject private var engine: WallpaperEngine
    @EnvironmentObject private var displays: DisplayManager
    @EnvironmentObject private var library: WallpaperLibrary

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            if engine.assignments.isEmpty {
                Text("No wallpaper is running, so Aether uses almost no energy.").foregroundStyle(.secondary)
            }
            ForEach(displays.displays) { display in
                if let assignment = engine.assignments[display.id] {
                    let item = library.wallpaper(id: assignment.wallpaperID)
                    LabeledContent {
                        Text(state(for: display.id)).foregroundStyle(.secondary)
                    } label: {
                        VStack(alignment: .leading, spacing: 2) {
                            Text(display.name)
                            Text(kindLabel(item)).font(.caption).foregroundStyle(.secondary)
                        }
                    }
                }
            }
            Text("Stills with effects draw only when something moves. Videos use the Mac’s media engine. Paused displays use almost nothing.")
                .font(.caption).foregroundStyle(.secondary)
        }
    }

    private func state(for displayID: String) -> String {
        if engine.isShowingIdleScreen { return String(localized: "Screen saver mode") }
        if engine.isManuallyPaused { return String(localized: "Paused by you") }
        if let reason = engine.suspensionReason { return String(localized: "Paused for \(reason)") }
        if engine.isCovered(displayID: displayID) { return String(localized: "Paused: covered by a window") }
        return String(localized: "Playing")
    }

    private func kindLabel(_ item: Wallpaper?) -> String {
        guard let item else { return String(localized: "Unavailable wallpaper") }
        if item.kind == .animated {
            return engine.livingScene.needsVideoOverlay ? String(localized: "Video with effects") : String(localized: "Video")
        }
        return item.usesScene || engine.livingScene.needsRenderer ? String(localized: "Still with effects") : String(localized: "Still image")
    }
}

/// Settings → Storage → Temporary Files: how much space they take, a button that shows its
/// progress, and what it freed (0.64.9; before, the button gave no sign that it had worked).
private struct TemporaryFilesControls: View {
    @State private var size: Int64?
    @State private var freeing = false
    @State private var freed: Int64?

    var body: some View {
        LabeledContent("Space used") {
            if let size { Text(TemporaryFiles.formatted(size)) } else { ProgressView().controlSize(.small) }
        }
        HStack(spacing: 12) {
            Button {
                Task { await freeUp() }
            } label: {
                if freeing {
                    HStack(spacing: 6) { ProgressView().controlSize(.small); Text("Freeing Up Space…") }
                } else {
                    Text("Free Up Space")
                }
            }
            .buttonStyle(RibbonButtonStyle(compact: true))
            .disabled(freeing || size == 0)
            if let freed {
                Label {
                    if freed > 0 { Text("Freed \(TemporaryFiles.formatted(freed))") } else { Text("Nothing to free") }
                } icon: {
                    Image(systemName: "checkmark.circle.fill").foregroundStyle(AetherTheme.live)
                }
                .font(.callout)
                .transition(.opacity)
                .accessibilityAddTraits(.updatesFrequently)
            }
        }
        SettingsNote("Removes small previews and 3D depth data that Aether makes again when needed. Your wallpapers are not affected.")
            .task { size = await TemporaryFiles.currentSize() }
    }

    private func freeUp() async {
        freeing = true
        freed = nil
        let start = Date()
        let bytes = await TemporaryFiles.freeUp()
        // Keep the progress visible for a moment so the click is seen to do something.
        let elapsed = Date().timeIntervalSince(start)
        if elapsed < 0.6 { try? await Task.sleep(for: .seconds(0.6 - elapsed)) }
        size = await TemporaryFiles.currentSize()
        withAnimation { freed = bytes; freeing = false }
    }
}
