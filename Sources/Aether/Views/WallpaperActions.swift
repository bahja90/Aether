import SwiftUI

/// An explicit button, separate from opening the preview/details.
struct WallpaperDownloadButton: View {
    let wallpaper: Wallpaper
    var displayID: String? = nil
    var scalingMode: WallpaperScalingMode = .fill
    var crop: CropPosition? = nil
    @EnvironmentObject private var library: WallpaperLibrary
    @EnvironmentObject private var engine: WallpaperEngine
    @EnvironmentObject private var displays: DisplayManager
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var task: Task<Void, Never>?
    private var current: Wallpaper { library.wallpaper(id: wallpaper.id) ?? wallpaper }
    private var downloading: Bool { library.downloadingID == wallpaper.id }
    private var ready: Bool { current.playableURL != nil }
    private var targetDisplay: DisplayProfile? {
        if let displayID { return displays.displays.first { $0.id == displayID } }
        return displays.displays.first
    }

    var body: some View {
        Button {
            if ready, let display = targetDisplay {
                engine.apply(current, to: display, scalingMode: scalingMode, displayManager: displays, cropPosition: crop)
            } else if task == nil {
                task = Task { _ = await library.downloadWallpaper(current); task = nil }
            }
        } label: {
            Group {
                if downloading {
                    ProgressView(value: library.downloadProgress)
                        .progressViewStyle(.circular).controlSize(.small)
                } else {
                    Image(systemName: ready ? "play.fill" : "arrow.down")
                        .contentTransition(.identity)
                }
            }
            .frame(width: 30, height: 30)
            .background(.regularMaterial, in: Circle())
        }
        .buttonStyle(.plain)
        .disabled(downloading || (!ready && library.downloadingID != nil) || (ready && targetDisplay == nil))
        .help(ready ? "Downloaded · Apply to \(targetDisplay?.name ?? "display")" : "Download wallpaper for offline use")
        .accessibilityLabel(downloading ? "Downloading \(Int(library.downloadProgress * 100)) percent" : ready ? "Apply \(wallpaper.title)" : "Download \(wallpaper.title)")
        .animation(reduceMotion ? nil : .easeInOut(duration: 0.25), value: ready)
    }
}

struct PlaybackSpeedControl: View {
    let wallpaper: Wallpaper
    @EnvironmentObject private var library: WallpaperLibrary
    @EnvironmentObject private var engine: WallpaperEngine
    private var current: Wallpaper { library.wallpaper(id: wallpaper.id) ?? wallpaper }
    var body: some View {
        GroupBox("Playback Speed") {
            VStack(alignment: .leading, spacing: 8) {
                LabeledContent("Speed", value: String(format: "%.2f×", current.effectivePlaybackRate))
                Slider(value: Binding(get: { Double(current.effectivePlaybackRate) }, set: {
                    library.setPlaybackRate(Float($0), for: current)
                    engine.setPlaybackRate(Float($0), for: current.id)
                }), in: 0.5...2, step: 0.05)
                .accessibilityLabel("Playback speed")
                .accessibilityValue(String(format: "%.2f times", current.effectivePlaybackRate))
                HStack {
                    Text("0.5×")
                    Spacer()
                    Button("Reset to 1×") {
                        library.setPlaybackRate(1, for: current)
                        engine.setPlaybackRate(1, for: current.id)
                    }
                    Spacer()
                    Text("2×")
                }
                Text("Uses the video's original frames. Slower playback can look less fluid with low-frame-rate sources.")
                    .font(.caption).foregroundStyle(.secondary)
            }.padding(.top, 4)
        }
    }
}

struct WallpaperTagsEditor: View {
    let wallpaper: Wallpaper
    @EnvironmentObject private var library: WallpaperLibrary
    @State private var draft = ""
    private var current: Wallpaper { library.wallpaper(id: wallpaper.id) ?? wallpaper }
    var body: some View {
        GroupBox("Tags · up to 5") {
            VStack(alignment: .leading, spacing: 8) {
                if !current.displayTags.isEmpty {
                    Text(current.displayTags.map { "#\($0)" }.joined(separator: "  "))
                        .font(.caption).textSelection(.enabled)
                }
                TextField("Tags, separated by commas", text: $draft)
                    .onSubmit { save() }
                HStack {
                    Text("\(current.displayTags.count)/5 · Searchable in your library")
                        .font(.caption).foregroundStyle(.secondary)
                    Spacer()
                    Button("Save Tags") { save() }
                }
            }.padding(.top, 4)
        }
        .onAppear { draft = current.displayTags.joined(separator: ", ") }
        .onChange(of: wallpaper.id) { _, _ in draft = current.displayTags.joined(separator: ", ") }
    }
    private func save() {
        library.setTags(draft.components(separatedBy: ","), for: current)
        draft = current.displayTags.joined(separator: ", ")
    }
}

struct FooterPurchaseButton: View {
    @ObservedObject private var store = PurchaseStore.shared
    @State private var showMessage = false
    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack {
                Button {
                    Task {
                        if store.product == nil { await store.loadProduct() }
                        if store.product != nil { await store.purchase() }
                        showMessage = store.message != nil
                    }
                } label: {
                    if store.isWatermarkRemoved {
                        Label("Thank You for Your Support", systemImage: "checkmark.seal.fill")
                            .foregroundStyle(.green)
                    } else if store.isBusy {
                        HStack { ProgressView().controlSize(.small); Text("Processing…") }
                    } else {
                        Text(store.product.map { "Support This Art · \($0.displayPrice)" } ?? "Support This Art")
                    }
                }
                .disabled(store.isBusy || store.isWatermarkRemoved)
                .help("One-time purchase to remove the watermark from catalog wallpapers")
                Button("Restore Purchases") {
                    Task { await store.restore(); showMessage = store.message != nil }
                }
                .disabled(store.isBusy)
                .controlSize(.small)
            }
            Text(store.isWatermarkRemoved ? "Catalog wallpapers are watermark-free" : "One-time purchase · No subscription")
                .font(.caption).foregroundStyle(.secondary)
        }
        .task { await store.start() }
        .alert("Support This Art", isPresented: $showMessage) {
            Button("OK", role: .cancel) { }
        } message: { Text(store.message ?? "") }
    }
}
