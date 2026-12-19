import SwiftUI

struct PlaybackStatusView: View {
    /// Aurora layout: show only import progress and playback problems (status and pause are in the sidebar).
    var issuesOnly = false
    @Environment(\.openSettings) private var openSettings
    @EnvironmentObject private var engine: WallpaperEngine
    @EnvironmentObject private var library: WallpaperLibrary
    @EnvironmentObject private var displays: DisplayManager
    @EnvironmentObject private var system: SystemStateMonitor

    /// Only the displays connected now (0.65.3).
    private var running: [DisplayAssignment] { engine.connectedAssignments(on: displays.displays) }
    /// App Store screenshots show the footer as a customer sees it: collapsed, without the
    /// CI runner's own Reduce Motion pause. Layout review captures keep the list expanded.
    /// The App Store build never reads these capture variables.
    #if APPSTORE
    private static let isStoreCapture = false
    @State private var expanded = false
    #else
    private static let isStoreCapture = ProcessInfo.processInfo.environment["AETHER_STORE_SCREENSHOTS"] == "YES"
    @State private var expanded = ProcessInfo.processInfo.environment["AETHER_LAYOUT_CAPTURE_DIRECTORY"] != nil
        && ProcessInfo.processInfo.environment["AETHER_STORE_SCREENSHOTS"] != "YES"
    #endif
    @State private var retrying = false

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            if library.isImporting {
                HStack(spacing: 10) {
                    ProgressView().controlSize(.small)
                    Text("Importing \(library.importingName ?? "wallpaper")…").lineLimit(1)
                }
                .accessibilityElement(children: .combine)
            }
            if let issue = engine.playbackIssue {
                VStack(alignment: .leading, spacing: 8) {
                    Label(issue.message, systemImage: "exclamationmark.triangle")
                        .foregroundStyle(.orange)
                        .lineLimit(3)
                        .help(issue.message)
                    HStack {
                        Button(LocalizedStringKey(retrying ? "Checking…" : "Retry")) { retry(issue) }
                            .disabled(retrying || library.wallpaper(id: issue.wallpaperID) == nil
                                || !displays.displays.contains(where: { $0.id == issue.displayID }))
                        Menu("Choose Another") {
                            ForEach(library.wallpapers.filter { $0.playableURL != nil }) { wallpaper in
                                Button(wallpaper.title) {
                                    guard let display = displays.displays.first(where: { $0.id == issue.displayID }) else { return }
                                    engine.apply(wallpaper, to: display, scalingMode: .fill, displayManager: displays, byUser: true)
                                }
                                .disabled(!displays.displays.contains(where: { $0.id == issue.displayID }))
                            }
                            Divider()
                            Button("Import Wallpaper…") {
                                library.selection = nil
                                library.presentImporter = true
                            }
                        }
                        Button("Dismiss") { engine.playbackIssue = nil }
                    }
                }
                Divider()
            }
            if expanded, !issuesOnly {
                ScrollView {
                    VStack(alignment: .leading, spacing: 0) {
                        ForEach(running, id: \.displayID) { assignment in
                            HStack {
                                VStack(alignment: .leading, spacing: 3) {
                                    Text(library.wallpaper(id: assignment.wallpaperID)?.title ?? String(localized: "Unavailable wallpaper"))
                                        .font(.callout.weight(.medium))
                                        .lineLimit(1).truncationMode(.middle)
                                    Text(displayLabel(assignment)).font(.caption).foregroundStyle(.secondary)
                                }
                                Spacer()
                                Button("Stop") { engine.stopWallpaper(on: assignment.displayID) }
                                    .controlSize(.small)
                                    .accessibilityLabel("Stop wallpaper on \(displayLabel(assignment))")
                            }
                            .padding(.vertical, 5)
                        }
                        if running.isEmpty {
                            Text("No wallpaper is running. Choose one in the gallery and press Apply.")
                                .font(.callout).foregroundStyle(.secondary)
                        }
                    }
                }
                .frame(height: min(160, CGFloat(max(1, running.count)) * 44))
                Divider()
            }
            if !issuesOnly {
            ViewThatFits(in: .horizontal) {
                HStack(alignment: .center, spacing: AetherTheme.Spacing.m) {
                    statusToggle
                    Spacer(minLength: AetherTheme.Spacing.m)
                    playbackControls
                }
                VStack(alignment: .leading, spacing: AetherTheme.Spacing.s) {
                    statusToggle
                    playbackControls
                }
            }
            }
        }
        .padding(.horizontal, 16).padding(.vertical, 8)
        .background(.regularMaterial)
        .overlay(alignment: .top) { Divider() }
    }

    /// One-line summary; clicking it reveals the per-display list.
    private var statusToggle: some View {
        Button { expanded.toggle() } label: {
            HStack(spacing: AetherTheme.Spacing.s) {
                Image(systemName: "chevron.right")
                    .font(.caption.weight(.semibold))
                    .rotationEffect(.degrees(expanded ? 90 : 0))
                    .foregroundStyle(.secondary)
                Image(systemName: statusSymbol)
                    .foregroundStyle(engine.playbackIssue != nil ? Color.orange : (engine.suspensionReason != nil ? Color.secondary : Color.green))
                Text(statusText).lineLimit(1).truncationMode(.tail)
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .help(statusText)
        .accessibilityLabel(Text(statusText))
        .accessibilityHint(expanded ? "Hide display list" : "Show which wallpaper runs on each display")
    }

    private var statusSymbol: String {
        if engine.playbackIssue != nil { return "exclamationmark.triangle.fill" }
        if engine.suspensionReason != nil || engine.isManuallyPaused { return "pause.circle.fill" }
        return running.isEmpty ? "display" : "play.circle.fill"
    }

    private var statusText: String {
        if let until = engine.pauseUntil, engine.isManuallyPaused {
            return String(localized: "Paused until \(until.formatted(date: Calendar.current.isDateInToday(until) ? .omitted : .abbreviated, time: .shortened))")
        }
        if engine.pauseUntilNextLogin, engine.isManuallyPaused { return String(localized: "Paused until next login") }
        if let reason = engine.suspensionReason, !Self.isStoreCapture { return String(localized: "Animation paused for \(reason)") }
        if running.isEmpty {
            return engine.status == String(localized: "Ready") ? String(localized: "No wallpaper running") : engine.status
        }
        let count = running.count
        return count == 1 ? String(localized: "Running on 1 display") : String(localized: "Running on \(count) displays")
    }

    private var playbackControls: some View {
        HStack(alignment: .center, spacing: AetherTheme.Spacing.m) {
            FooterPurchaseButton()
            pauseButton
            settingsButton
        }
    }

    @ViewBuilder private var pauseButton: some View {
        if !engine.assignments.isEmpty {
            Button {
                engine.isManuallyPaused.toggle()
                engine.updatePlaybackPolicy(system: system)
            } label: {
                Image(systemName: engine.isManuallyPaused ? "play.fill" : "pause.fill")
            }
            .help(engine.isManuallyPaused ? "Resume animation (⌥⌘P)" : "Pause animation (⌥⌘P). Right-click to pause for a while.")
            .accessibilityLabel(Text(LocalizedStringKey(engine.isManuallyPaused ? "Resume animation" : "Pause animation")))
            .contextMenu {
                ForEach(PauseDuration.allCases) { duration in
                    Button(duration.title) { engine.pause(for: duration, system: system) }
                }
            }
        }
    }

    private var settingsButton: some View {
        Button { openSettings() } label: { Image(systemName: "gearshape") }
            .help("Settings (⌘,)")
            .accessibilityLabel("Open Aether Settings")
    }

    private func displayLabel(_ assignment: DisplayAssignment) -> String {
        guard let display = displays.displays.first(where: { $0.id == assignment.displayID }) else {
            return "Disconnected display · saved assignment"
        }
        let item = library.wallpaper(id: assignment.wallpaperID)
        let state: String
        if !engine.isRendering(on: display.id) { state = "Not running" }
        else if item?.kind == .staticImage && item?.usesScene != true { state = "Static" }
        else if let reason = engine.suspensionReason { state = "Paused for \(reason)" }
        else { state = "Playing" }
        return "\(display.name) · \(state)"
    }

    private func retry(_ issue: PlaybackIssue) {
        guard let wallpaper = library.wallpaper(id: issue.wallpaperID),
              let display = displays.displays.first(where: { $0.id == issue.displayID }) else { return }
        retrying = true
        Task { @MainActor in
            defer { retrying = false }
            if wallpaper.sourceURL != nil {
                do { _ = try await WallpaperAssetInspector.inspect(wallpaper) }
                catch {
                    engine.playbackIssue = PlaybackIssue(wallpaperID: issue.wallpaperID,
                        displayID: issue.displayID, message: error.localizedDescription)
                    return
                }
            }
            let mode = engine.assignments[display.id]?.scalingMode ?? .fill
            engine.apply(wallpaper, to: display, scalingMode: mode, displayManager: displays)
        }
    }
}

