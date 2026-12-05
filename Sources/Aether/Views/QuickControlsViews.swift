import AppKit
import SwiftUI

/// "Applied “X” · Undo" note after a user change; disappears after a few seconds.
struct UndoToastView: View {
    @EnvironmentObject private var engine: WallpaperEngine
    @EnvironmentObject private var library: WallpaperLibrary
    @EnvironmentObject private var displays: DisplayManager

    var body: some View {
        if let notice = engine.undoNotice, engine.trial == nil {
            HStack(spacing: 12) {
                Image(systemName: "checkmark.circle.fill").foregroundStyle(.green)
                Text("Applied “\(notice.title)”").lineLimit(1).truncationMode(.middle)
                Button("Undo") { engine.undoLastChange(library: library, displayManager: displays) }
                    .keyboardShortcut("z", modifiers: .command)
                    .help("Undo this wallpaper change (⌘Z)")
                Button { engine.dismissUndoNotice() } label: { Image(systemName: "xmark") }
                    .buttonStyle(.borderless).accessibilityLabel("Dismiss")
            }
            .padding(.horizontal, 16).padding(.vertical, 10)
            .background(.regularMaterial, in: Capsule())
            .shadow(radius: 12, y: 4)
            .padding(.bottom, 64)
            .transition(.move(edge: .bottom).combined(with: .opacity))
            .task(id: notice.id) {
                try? await Task.sleep(for: .seconds(6))
                if engine.undoNotice?.id == notice.id { withAnimation { engine.dismissUndoNotice() } }
            }
        }
    }
}

/// Countdown with Keep / Revert while a wallpaper is being tried.
struct TrialBannerView: View {
    @EnvironmentObject private var engine: WallpaperEngine
    @EnvironmentObject private var library: WallpaperLibrary
    @EnvironmentObject private var displays: DisplayManager

    var body: some View {
        if let trial = engine.trial {
            TimelineView(.periodic(from: .now, by: 1)) { context in
                let remaining = max(0, Int(trial.endsAt.timeIntervalSince(context.date).rounded(.up)))
                HStack(spacing: 14) {
                    ProgressView(value: Double(remaining), total: WallpaperTrial.defaultDuration)
                        .progressViewStyle(.circular).controlSize(.small)
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Trying “\(trial.title)”").font(.headline).lineLimit(1)
                        Text("Your previous wallpaper returns in \(remaining) s").font(.caption).foregroundStyle(.secondary)
                    }
                    Spacer(minLength: 8)
                    Button("Revert") { engine.revertTrial(library: library, displayManager: displays) }
                        .keyboardShortcut(.cancelAction)
                    Button("Keep") { engine.keepTrial() }
                        .buttonStyle(.borderedProminent)
                        .keyboardShortcut(.defaultAction)
                }
            }
            .padding(14)
            .frame(maxWidth: 520)
            .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 16))
            .shadow(radius: 14, y: 6)
            .padding(.top, 12)
            .transition(.move(edge: .top).combined(with: .opacity))
        }
    }
}

/// Toolbar button with a badge; opens the downloads panel.
struct DownloadsToolbarButton: View {
    @EnvironmentObject private var library: WallpaperLibrary
    @State private var showing = false

    var body: some View {
        Button { showing.toggle() } label: {
            Label("Downloads", systemImage: library.hasDownloadActivity ? "arrow.down.circle.fill" : "arrow.down.circle")
        }
        .help("Downloads")
        .overlay(alignment: .topTrailing) {
            let count = library.downloadQueue.count + (library.downloadingID == nil ? 0 : 1)
            if count > 0 {
                Text("\(count)").font(.system(size: 9, weight: .bold)).foregroundStyle(.white)
                    .padding(.horizontal, 4).background(Color.accentColor, in: Capsule())
                    // Stays inside the toolbar's bounds so it is never clipped.
                    .offset(x: 3, y: 1).allowsHitTesting(false)
            }
        }
        .popover(isPresented: $showing, arrowEdge: .bottom) { DownloadsPanel() }
    }
}

struct DownloadsPanel: View {
    @EnvironmentObject private var library: WallpaperLibrary

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Text("Downloads").font(.headline)
                Spacer()
                if library.hasDownloadActivity {
                    Button(LocalizedStringKey(library.isDownloadQueuePaused ? "Resume" : "Pause")) {
                        library.isDownloadQueuePaused ? library.resumeDownloads() : library.pauseDownloads()
                    }
                    Button("Cancel All", role: .destructive) { library.cancelAllDownloads() }
                } else if !library.finishedDownloads.isEmpty || !library.failedDownloads.isEmpty {
                    Button("Clear") { library.clearFinishedDownloads() }
                }
            }
            if let id = library.downloadingID, let item = library.wallpaper(id: id) {
                row(item) {
                    ProgressView(value: library.downloadProgress)
                    Text("\(Int(library.downloadProgress * 100))%").monospacedDigit().font(.caption)
                    Button { library.cancelDownload(id) } label: { Image(systemName: "xmark.circle.fill") }
                        .buttonStyle(.borderless).help("Cancel")
                }
            }
            if library.isDownloadQueuePaused, !library.downloadQueue.isEmpty {
                Label("Paused. Downloads continue where they stopped.", systemImage: "pause.circle")
                    .font(.caption).foregroundStyle(.secondary)
            }
            ScrollView {
                VStack(alignment: .leading, spacing: 8) {
                    ForEach(library.downloadQueue, id: \.self) { id in
                        if let item = library.wallpaper(id: id) {
                            row(item) {
                                Text(size(item)).font(.caption).foregroundStyle(.secondary)
                                Text("Waiting").font(.caption).foregroundStyle(.secondary)
                                Button { library.cancelDownload(id) } label: { Image(systemName: "xmark.circle") }
                                    .buttonStyle(.borderless).help("Remove from queue")
                            }
                        }
                    }
                    ForEach(Array(library.failedDownloads.keys), id: \.self) { id in
                        if let item = library.wallpaper(id: id) {
                            row(item) {
                                Text("Failed").font(.caption).foregroundStyle(.red)
                                    .help(library.failedDownloads[id] ?? "")
                                Button("Retry") { library.enqueueDownloads([item]) }.controlSize(.small)
                            }
                        }
                    }
                    ForEach(library.finishedDownloads, id: \.self) { id in
                        if let item = library.wallpaper(id: id) {
                            row(item) { Image(systemName: "checkmark.circle.fill").foregroundStyle(.green) }
                        }
                    }
                }
            }
            .frame(maxHeight: 320)
            if !library.hasDownloadActivity && library.finishedDownloads.isEmpty && library.failedDownloads.isEmpty {
                Text("No downloads. Wallpapers you download appear here.")
                    .font(.callout).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
            }
        }
        .padding(16).frame(width: 380)
    }

    private func row<Trailing: View>(_ item: Wallpaper, @ViewBuilder trailing: () -> Trailing) -> some View {
        HStack(spacing: 10) {
            WallpaperMediaView(wallpaper: item, isPlaybackEnabled: false)
                .frame(width: 56, height: 34).clipShape(RoundedRectangle(cornerRadius: 5))
            Text(item.title).lineLimit(1).truncationMode(.middle)
            Spacer(minLength: 6)
            trailing()
        }
    }

    private func size(_ item: Wallpaper) -> String {
        ByteCountFormatter.string(fromByteCount: item.remoteAsset?.byteCount ?? 0, countStyle: .file)
    }
}

/// Records a global shortcut: click, then press the key combination.
struct ShortcutRecorder: View {
    let action: HotKeyManager.Action
    @ObservedObject var manager = HotKeyManager.shared
    @State private var recording = false
    @State private var monitor: Any?
    @State private var hint: String?

    var body: some View {
        HStack {
            Text(action.title)
            Spacer()
            if manager.conflicts.contains(action) {
                Image(systemName: "exclamationmark.triangle.fill").foregroundStyle(.orange)
                    .help("Another app already uses this combination. Choose a different one.")
            }
            Button(recording ? String(localized: "Press keys…") : (manager.shortcuts[action]?.display ?? String(localized: "Not set"))) {
                recording ? stop() : start()
            }
            .monospaced()
            .frame(minWidth: 110)
            if manager.shortcuts[action] != nil, !recording {
                Button { manager.set(nil, for: action) } label: { Image(systemName: "xmark.circle.fill") }
                    .buttonStyle(.borderless).help("Remove shortcut")
                    .accessibilityLabel(Text("Remove shortcut"))
            }
        }
        .overlay(alignment: .bottomLeading) {
            if let hint { Text(hint).font(.caption2).foregroundStyle(.orange).offset(y: 14) }
        }
        .onDisappear { stop() }
    }

    private func start() {
        recording = true; hint = nil
        monitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { event in
            if event.keyCode == 53 { stop(); return nil } // Escape cancels
            let modifiers = HotKeyManager.carbonModifiers(from: event.modifierFlags)
            guard HotKeyManager.isAcceptable(modifiers) else {
                hint = String(localized: "Include ⌘, ⌥ or ⌃")
                return nil
            }
            let label = HotKeyManager.keyLabel(keyCode: event.keyCode, characters: event.charactersIgnoringModifiers)
            manager.set(.init(keyCode: UInt32(event.keyCode), carbonModifiers: modifiers, keyLabel: label), for: action)
            stop()
            return nil
        }
    }

    private func stop() {
        recording = false
        if let monitor { NSEvent.removeMonitor(monitor) }
        monitor = nil
    }
}
