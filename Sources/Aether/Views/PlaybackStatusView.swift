import SwiftUI

struct PlaybackStatusView: View {
    @Environment(\.openSettings) private var openSettings
    @EnvironmentObject private var engine: WallpaperEngine
    @EnvironmentObject private var library: WallpaperLibrary
    @EnvironmentObject private var displays: DisplayManager
    @EnvironmentObject private var system: SystemStateMonitor
    @State private var expanded = ProcessInfo.processInfo.environment["AETHER_LAYOUT_CAPTURE_DIRECTORY"] != nil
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
                        Button(retrying ? "Checking…" : "Retry") { retry(issue) }
                            .disabled(retrying || library.wallpaper(id: issue.wallpaperID) == nil
                                || !displays.displays.contains(where: { $0.id == issue.displayID }))
                        Menu("Choose Another") {
                            ForEach(library.wallpapers.filter { $0.playableURL != nil }) { wallpaper in
                                Button(wallpaper.title) {
                                    guard let display = displays.displays.first(where: { $0.id == issue.displayID }) else { return }
                                    engine.apply(wallpaper, to: display, scalingMode: .fill, displayManager: displays)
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
            DisclosureGroup(isExpanded: $expanded) {
                ScrollView {
                VStack(alignment: .leading, spacing: 0) {
                ForEach(engine.assignments.values.sorted(by: { $0.displayID < $1.displayID }), id: \.displayID) { assignment in
                    HStack {
                        VStack(alignment: .leading, spacing: 3) {
                            Text(library.wallpaper(id: assignment.wallpaperID)?.title ?? "Unavailable wallpaper")
                                .font(.callout.weight(.medium))
                                .lineLimit(1).truncationMode(.middle)
                            Text(displayLabel(assignment)).font(.caption).foregroundStyle(.secondary)
                        }
                        Spacer()
                        Button("Stop") { engine.stopWallpaper(on: assignment.displayID) }
                            .accessibilityLabel("Stop wallpaper on \(displayLabel(assignment))")
                    }
                    .padding(.top, 8)
                }
                if engine.assignments.isEmpty { Text("Choose a wallpaper to get started.").foregroundStyle(.secondary) }
                }
                }
                .frame(height: min(160, CGFloat(max(1, engine.assignments.count)) * 52))
            } label: {
                HStack {
                    Label(engine.suspensionReason.map { "Animation paused for \($0)" } ?? engine.status,
                          systemImage: engine.playbackIssue != nil ? "exclamationmark.triangle" : "display")
                        .lineLimit(2)
                    Spacer()

                }
            }
        }
        .safeAreaInset(edge: .bottom, spacing: 0) {
            ViewThatFits(in: .horizontal) {
                HStack(alignment: .center, spacing: 12) {
                    playbackControls
                }
                VStack(alignment: .leading, spacing: 10) {
                    FooterPurchaseButton()
                    HStack {
                        pauseButton
                        Spacer()
                        settingsButton
                    }
                }
            }
            .padding(.top, 8)
        }
        .padding(.horizontal, 16).padding(.vertical, 10)
        .background(.regularMaterial)
    }

    private var playbackControls: some View {
        HStack(alignment: .center, spacing: 12) {
            FooterPurchaseButton()
            Spacer(minLength: 12)
            pauseButton
            settingsButton
        }
    }

    @ViewBuilder private var pauseButton: some View {
        if !engine.assignments.isEmpty {
            Button(engine.isManuallyPaused ? "Resume" : "Pause") {
                engine.isManuallyPaused.toggle()
                engine.updatePlaybackPolicy(system: system)
            }
            .help("Manual pause; other power protections remain active")
        }
    }

    private var settingsButton: some View {
        Button { openSettings() } label: { Image(systemName: "gearshape") }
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

