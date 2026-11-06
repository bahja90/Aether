import AppKit
import SwiftUI

struct SettingsView: View {
    @EnvironmentObject private var engine: WallpaperEngine
    @EnvironmentObject private var displays: DisplayManager
    @EnvironmentObject private var library: WallpaperLibrary
    @EnvironmentObject private var system: SystemStateMonitor
    @EnvironmentObject private var launchAtLogin: LaunchAtLoginManager
    @EnvironmentObject private var updates: UpdateService
    @AppStorage("Aether.CompletedOnboarding") private var completedOnboarding = false

    var body: some View {
        TabView {
            general
                .tabItem { Label("General", systemImage: "gear") }
            performance
                .tabItem { Label("Performance", systemImage: "gauge.with.dots.needle.67percent") }
            storage
                .tabItem { Label("Storage", systemImage: "internaldrive") }
            about
                .tabItem { Label("About", systemImage: "info.circle") }
        }
        .padding(18)
        .frame(width: 590, height: 410)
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
            Section("Startup") {
                Toggle("Launch Aether at login", isOn: Binding(
                    get: { launchAtLogin.isEnabled },
                    set: { launchAtLogin.setEnabled($0) }
                ))
                Text("Saved display assignments are restored when Aether opens.")
                    .font(.caption).foregroundStyle(.secondary)
                Button("Show Onboarding Again") { completedOnboarding = false }
            }
            Section("Playback") {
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
            Section("Quality") {
                Picker("Playback quality", selection: $engine.performanceMode) {
                    ForEach(PerformanceMode.allCases) { mode in
                        Text(mode.rawValue).tag(mode)
                    }
                }
                Text(engine.performanceMode.description)
                    .font(.caption).foregroundStyle(.secondary)
            }
            Section("Automatic Pausing") {
                Toggle("Pause animated wallpapers on battery", isOn: $engine.pauseOnBattery)
                Toggle("Pause when another app is full screen", isOn: $engine.pauseForFullScreenApps)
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
                LabeledContent("Imported wallpapers", value: "\(library.wallpapers.filter { $0.sourceURL != nil }.count)")
                LabeledContent("Storage used", value: ByteCountFormatter.string(fromByteCount: library.libraryStorageBytes, countStyle: .file))
                Button("Show Library in Finder") {
                    guard let url = library.wallpapers.compactMap(\.sourceURL).first?.deletingLastPathComponent() else { return }
                    NSWorkspace.shared.activateFileViewerSelecting([url])
                }
                .disabled(library.wallpapers.allSatisfy { $0.sourceURL == nil })
            }
            Section("Diagnostics") {
                Button("Export Diagnostic Log…") { exportDiagnostics() }
                Text("Logs contain Aether events, not wallpaper files or personal content.")
                    .font(.caption).foregroundStyle(.secondary)
            }
        }
        .formStyle(.grouped)
    }

    private var about: some View {
        Form {
            Section("Aether") {
                LabeledContent("Version", value: version)
                LabeledContent("Architecture", value: "Apple Silicon")
                LabeledContent("Minimum system", value: "macOS 14")
                LabeledContent("Updates", value: updates.status)
                Button(updates.isChecking ? "Checking…" : "Check for Updates") {
                    Task { await updates.checkForUpdates() }
                }
                .disabled(!updates.isConfigured || updates.isChecking)
                if let update = updates.availableUpdate {
                    Link("Download Aether \(update.version)", destination: update.downloadURL)
                }
            }
            Section("Privacy") {
                Text("Aether’s local library, preferences, and diagnostics stay on this Mac. The Core Complete build has no account or analytics service.")
                    .foregroundStyle(.secondary)
            }
        }
        .formStyle(.grouped)
    }

    private var version: String {
        let marketing = Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "Development"
        let build = Bundle.main.object(forInfoDictionaryKey: "CFBundleVersion") as? String ?? "Local"
        return "\(marketing) (\(build))"
    }

    private func exportDiagnostics() {
        Task {
            let text = await DiagnosticsService.shared.exportText()
            let panel = NSSavePanel()
            panel.nameFieldStringValue = "Aether-Diagnostics.txt"
            guard panel.runModal() == .OK, let url = panel.url else { return }
            try? text.write(to: url, atomically: true, encoding: .utf8)
        }
    }
}
