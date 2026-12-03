import AppKit
import SwiftUI
import UniformTypeIdentifiers

struct SettingsView: View {
    @EnvironmentObject private var preferences: AppPreferences
    @EnvironmentObject private var engine: WallpaperEngine
    @EnvironmentObject private var displays: DisplayManager
    @EnvironmentObject private var library: WallpaperLibrary
    @EnvironmentObject private var system: SystemStateMonitor
    @EnvironmentObject private var launchAtLogin: LaunchAtLoginManager
    @EnvironmentObject private var updates: UpdateService
    @EnvironmentObject private var automation: AutomationManager
    @ObservedObject private var cloud = CloudSyncService.shared
    @State private var backupMessage: String?
    @State private var pendingRestore: Data?
    @State private var restoreSummary = ""
    @State private var restoredNeedsRestart = false
    @AppStorage("Aether.CompletedOnboarding") private var completedOnboarding = false
    @State private var confirmingReset = false
    @State private var exportError: String?
    @State private var showingStorage = false

    var body: some View {
        TabView {
            general
                .tabItem { Label("General", systemImage: "gear") }
            performance
                .tabItem { Label("Performance", systemImage: "gauge.with.dots.needle.67percent") }
            LivingSceneSettingsView()
                .tabItem { Label("Effects", systemImage: "sparkles") }
            displaySettings
                .tabItem { Label("Displays", systemImage: "display.2") }
            shortcutSettings
                .tabItem { Label("Shortcuts", systemImage: "command") }
            storage
                .tabItem { Label("Storage", systemImage: "internaldrive") }
            about
                .tabItem { Label("About", systemImage: "info.circle") }
        }
        .padding(18)
        .frame(width: 680, height: 520)
        .background(WindowAppearance(appearance: preferences.appearance))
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
        .alert("Diagnostic Export Failed", isPresented: Binding(
            get: { exportError != nil }, set: { if !$0 { exportError = nil } }
        )) { Button("OK") { exportError = nil } } message: { Text(exportError ?? "Could not save the log.") }
        .alert("Launch at Login", isPresented: Binding(
            get: { launchAtLogin.errorMessage != nil },
            set: { if !$0 { launchAtLogin.errorMessage = nil } }
        )) {
            Button("OK", role: .cancel) { launchAtLogin.errorMessage = nil }
        } message: {
            Text(launchAtLogin.errorMessage ?? "The setting could not be changed.")
        }
    }

    private var general: some View {
        Form {
            Section("Purchase") { PurchaseControls() }
            Section("Community & Privacy") { CommunityPrivacyControls() }
            Section("Notifications") {
                Toggle("Tell me when new wallpapers arrive", isOn: $notifications.notifyNewWallpapers)
                Toggle("Tell me when downloads finish (while Aether is in the background)", isOn: $notifications.notifyDownloads)
                if notifications.permissionDenied {
                    Text("Notifications are turned off for Aether Engine in System Settings → Notifications.")
                        .font(.caption).foregroundStyle(.orange)
                }
            }
            Section("Backup & Sync") {
                Toggle("Sync favourites, playlists and effects with iCloud", isOn: $cloud.isEnabled)
                LabeledContent("iCloud", value: cloud.status)
                if let last = cloud.lastSync {
                    LabeledContent("Last synced", value: last.formatted(date: .abbreviated, time: .shortened))
                }
                Text("Uses your iCloud account; there is no Aether account. Wallpaper files and per-display settings stay on each Mac.")
                    .font(.caption).foregroundStyle(.secondary)
                HStack {
                    Button("Back Up Settings…") { backUp() }
                    Button("Restore from Backup…") { chooseBackup() }
                }
                Text("A backup holds your favourites, effects, clocks, playlists, schedules and preferences, not the wallpaper files.")
                    .font(.caption).foregroundStyle(.secondary)
            }
            Section("Startup") {
                Toggle("Launch Aether Engine at login", isOn: Binding(
                    get: { launchAtLogin.isEnabled },
                    set: { launchAtLogin.setEnabled($0) }
                ))
                Toggle("Restore wallpapers when Aether Engine opens", isOn: $preferences.restoreOnLaunch)
                Toggle("Show menu-bar icon", isOn: $preferences.showMenuBar)
                Text("Closing the window keeps wallpapers running. Quit Aether Engine from its app menu to exit.")
                    .font(.caption).foregroundStyle(.secondary)
                Button("Show Onboarding Again") { completedOnboarding = false }
            }
            Section("Appearance") {
                Picker("Theme", selection: $preferences.appearance) {
                    ForEach(AppAppearance.allCases) { appearance in Text(appearance.rawValue).tag(appearance) }
                }
                Text("System follows macOS Appearance automatically, including scheduled Light/Dark changes. Light and Dark override macOS for Aether Engine’s windows.")
                    .font(.caption).foregroundStyle(.secondary)
                Toggle("Use wallpaper colors in the interface", isOn: $preferences.useWallpaperColors)
                Button("Reset Appearance and Startup Preferences…") { confirmingReset = true }
            }
            Section("Playback") {
                Toggle("Animate wallpaper changes", isOn: $engine.crossfadeEnabled)
                Text("Choose fade, slow dissolve or slide in Settings → Effects. Transitions respect Reduce Motion.")
                    .font(.caption).foregroundStyle(.secondary)
                Toggle("Mute wallpaper audio", isOn: $engine.isMuted)
                LabeledContent("Current status", value: engine.status)
                LabeledContent("Connected displays", value: "\(displays.displays.count)")
                Button("Stop All Wallpapers") { engine.removeCurrentWallpaper() }
                    .disabled(engine.assignments.isEmpty)
            }
        }
        .formStyle(.grouped)
    }

    private var performance: some View {
        Form {
            EnergyOverview()
            PerformanceMonitorView()
            AudioInputSettingsView()
            Section("Quality") {
                Toggle("Animate previews", isOn: $preferences.animatePreviews)
                LabeledContent("Frame rate", value: "Automatic — Match Display")
                Text("Effects automatically follow each display’s refresh rate at any animation speed. Efficient mode limits desktop effects to 15 fps to save power.")
                    .font(.caption).foregroundStyle(.secondary)
                Picker("Playback quality", selection: $engine.performanceMode) {
                    ForEach(PerformanceMode.allCases) { mode in
                        Text(mode.rawValue).tag(mode)
                    }
                }
                Text(engine.performanceMode.description)
                    .font(.caption).foregroundStyle(.secondary)
            }
            Section("Motion Timing") {
                Text("Video speed defaults to 1× and can be adjusted from 0.5× to 2× in wallpaper details. Source frames are preserved; frame interpolation is not used.")
                    .font(.caption).foregroundStyle(.secondary)
            }
            Section("Automatic Pausing") {
                Toggle("Pause animated wallpapers on battery", isOn: $engine.pauseOnBattery)
                Toggle("Give newly connected displays the main display’s wallpaper", isOn: $engine.mirrorToNewDisplays)
                Toggle("Also set my own still images as the macOS desktop picture", isOn: $engine.syncSystemDesktop)
                    .help("Keeps the lock screen, Mission Control and the desktop after quitting in sync. Catalog wallpapers are never copied out of Aether.")
                Toggle("Pause when another app is full screen", isOn: $engine.pauseForFullScreenApps)
                Toggle("Pause a display while windows cover all of it", isOn: $engine.pauseWhenCovered)
                    .help("A zoomed or full-size window hides the wallpaper, so its animation stops until you can see it again.")
                LabeledContent("Power", value: system.isOnBattery ? "Battery" : "Power adapter")
                LabeledContent("Low Power Mode", value: system.isLowPowerModeEnabled ? "On" : "Off")
                LabeledContent("Thermal protection", value: system.isThermallyConstrained ? "Animation paused" : "Normal")
                Text("Animation pauses automatically during display sleep and serious thermal pressure.")
                    .font(.caption).foregroundStyle(.secondary)
            }
        }
        .formStyle(.grouped)
    }

    private var storage: some View {
        Form {
            Section("Wallpaper Library") {
                Button("Manage Storage…") { showingStorage = true }
                Button("Clear Preview Cache") { PreviewImageCache.clear() }
                Text("Clears temporary decoded previews from memory. Your wallpaper files and assignments are preserved.")
                    .font(.caption).foregroundStyle(.secondary)
                LabeledContent("Imported wallpapers", value: "\(library.wallpapers.filter { $0.sourceURL != nil }.count)")
                LabeledContent("Storage used", value: ByteCountFormatter.string(fromByteCount: library.libraryStorageBytes, countStyle: .file))
                Toggle("Remove catalog downloads not used for 30 days", isOn: $preferences.autoCleanDownloads)
                    .help("Runs when Aether opens. Never removes your own imports, favourites, wallpapers on screen or in a playlist. Removed catalog wallpapers can be downloaded again.")
            }
            Section("Diagnostics") {
                Button("Export Diagnostic Log…") { exportDiagnostics() }
                Text("Logs use anonymous identifiers instead of wallpaper titles and display names, and hide your user folder. Media files are not included.")
                    .font(.caption).foregroundStyle(.secondary)
            }
        }
        .formStyle(.grouped)
    }

    @ObservedObject private var hotKeys = HotKeyManager.shared
    @ObservedObject private var notifications = NotificationService.shared

    private var shortcutSettings: some View {
        Form {
            Section {
                Toggle("Use keyboard shortcuts everywhere", isOn: $hotKeys.isEnabled)
                Text("These work even when Aether Engine is in the background. Click a shortcut, then press a new key combination with ⌘, ⌥ or ⌃. Press Esc to cancel.")
                    .font(.caption).foregroundStyle(.secondary)
            }
            Section("Shortcuts") {
                ForEach(HotKeyManager.Action.allCases) { action in ShortcutRecorder(action: action) }
                Button("Restore Defaults") { hotKeys.resetToDefaults() }
            }
            .disabled(!hotKeys.isEnabled)
        }
        .formStyle(.grouped)
    }

    private var displaySettings: some View {
        Form {
            Section("Connected Displays") {
                ForEach(displays.displays) { display in
                    VStack(alignment: .leading, spacing: 5) {
                        Text(display.name).font(.headline)
                        Text(display.resolutionLabel).foregroundStyle(.secondary)
                        if let fps = display.maximumFramesPerSecond {
                            Text("Up to \(fps) Hz").font(.caption)
                        }
                        if let assignment = engine.assignments[display.id] {
                            Text(library.wallpaper(id: assignment.wallpaperID)?.title ?? "Unavailable wallpaper")
                            Text("Presentation: \(assignment.scalingMode.rawValue)").font(.caption)
                            Button("Stop on This Display") { engine.stopWallpaper(on: display.id) }
                        } else { Text("No wallpaper assigned").font(.caption) }
                    }
                }
                if displays.displays.isEmpty { Text("No displays detected") }
            }
            Section("Assignments") {
                Text("Choose display and Fill/Fit in wallpaper details or Studio. Connected displays retain separate assignments.")
                    .foregroundStyle(.secondary)
            }
        }
        .formStyle(.grouped)
    }

    private var about: some View {
        Form {
            Section("Aether Engine") {
                HStack(spacing: 14) {
                    Image(nsImage: NSApp.applicationIconImage).resizable().scaledToFit()
                        .frame(width: 56, height: 56).accessibilityHidden(true)
                    VStack(alignment: .leading, spacing: 3) {
                        Text("Aether Engine").font(.title2.bold())
                        Text("Your desktop, reimagined.").foregroundStyle(.secondary)
                    }
                }
                LabeledContent("Version", value: version)
                LabeledContent("Architecture", value: "Apple Silicon")
                LabeledContent("Minimum system", value: "macOS 14")
                LabeledContent("Updates", value: updates.status)
                Button(updates.isChecking ? "Checking…" : "Check for Updates") {
                    Task { await updates.checkForUpdates() }
                }
                .disabled(!updates.isConfigured || updates.isChecking)
                if let update = updates.availableUpdate {
                    Link("Download Aether Engine \(update.version)", destination: update.downloadURL)
                }
            }
            Section("Privacy") {
                Text("Your library, preferences and diagnostics stay on this Mac unless you turn on iCloud sync, which stores favourites, playlists and effect settings in your own iCloud account. No app account is required. Ratings and reports are sent only when you choose to send them. Optional usage sharing (active days and completed catalog downloads) is off by default. Purchases and restoration use Apple's App Store. Catalog, update and pack downloads contact their hosts. Optional microphone input is processed locally as loudness only, never recorded or uploaded.")
                    .foregroundStyle(.secondary)
            }
            Section("Acknowledgements") {
                Text("The 3D depth effect uses Depth Anything V2 Small (Lihe Yang et al.), in Apple's Core ML conversion, under the Apache License 2.0. It runs only on this Mac.")
                    .font(.callout).foregroundStyle(.secondary)
                Link("Apache License 2.0", destination: URL(string: "https://www.apache.org/licenses/LICENSE-2.0")!)
            }
            Section("Quick Guide") {
                Text("⌘O  Import wallpapers\nSpace  Quick Look the focused wallpaper\n←→↑↓  Move between wallpapers\n⌘Y  Quick Look the open wallpaper\n⌘F  Search the gallery\n⌘R  Refresh the catalog\n⌘L  Add or remove favorite\n⌘↩  Apply to the selected display\n⇧⌘↩  Apply to all displays\n⌘,  Open Settings\n⌥⌘P  Pause or resume animation\n⌥⌘.  Stop all wallpapers")
                    .font(.callout).textSelection(.enabled)
                Text("Right-click an imported wallpaper to rename it, reveal its file or move Aether Engine’s copy to Trash. Closing the window keeps playback running; click the Dock icon to return.")
                    .font(.caption).foregroundStyle(.secondary)
            }
        }
        .formStyle(.grouped)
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
            let data = try Data(contentsOf: url)
            let summary = try BackupService.summary(of: data)
            restoreSummary = String(localized: "\(summary.favorites) favourites, \(summary.playlists) playlists and \(summary.settings) settings will replace the current ones on this Mac.")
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

    private func exportDiagnostics() {
        Task {
            let text = await DiagnosticsService.shared.exportText()
            let panel = NSSavePanel()
            panel.nameFieldStringValue = "Aether Engine-Diagnostics.txt"
            guard panel.runModal() == .OK, let url = panel.url else { return }
            do { try text.write(to: url, atomically: true, encoding: .utf8) }
            catch { exportError = error.localizedDescription }
        }
    }
}



/// Settings → Performance: what each display is doing right now and why.
private struct EnergyOverview: View {
    @EnvironmentObject private var engine: WallpaperEngine
    @EnvironmentObject private var displays: DisplayManager
    @EnvironmentObject private var library: WallpaperLibrary

    var body: some View {
        Section("Energy") {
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
            Text("Stills with effects draw only when something moves. Videos use the Mac's media engine. Paused displays use almost nothing.")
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
