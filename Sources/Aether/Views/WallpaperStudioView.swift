import AppKit
import AVFoundation
import SwiftUI
import UniformTypeIdentifiers

struct WallpaperStudioView: View {
    @EnvironmentObject private var library: WallpaperLibrary
    @State private var selectedID: UUID?

    private var imported: [Wallpaper] {
        library.wallpapers.filter { $0.sourceURL != nil }
    }

    private var selectedWallpaper: Wallpaper? {
        guard let selectedID else { return nil }
        return library.wallpaper(id: selectedID)
    }

    var body: some View {
        HStack(spacing: 0) {
            VStack(alignment: .leading, spacing: 12) {
                Text("Wallpaper Studio")
                    .font(.title2.bold())
                    .padding(.horizontal, 16)
                    .padding(.top, 18)
                Text("Prepare imported media for your displays.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .padding(.horizontal, 16)

                List(selection: $selectedID) {
                    ForEach(imported) { wallpaper in
                        Label(
                            wallpaper.title,
                            systemImage: wallpaper.kind == .animated ? "play.rectangle" : "photo"
                        )
                        .tag(wallpaper.id)
                    }
                }
                .listStyle(.sidebar)

                Button { library.presentImporter = true } label: {
                    Label("Import Wallpaper", systemImage: "plus")
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(.bordered)
                .padding(16)
            }
            .frame(minWidth: 220, idealWidth: 250, maxWidth: 280)

            Divider()

            if let selectedWallpaper {
                WallpaperStudioEditor(wallpaper: selectedWallpaper)
                    .id(selectedWallpaper.id)
            } else {
                ContentUnavailableView(
                    "Choose an Imported Wallpaper",
                    systemImage: "slider.horizontal.3",
                    description: Text("Import an image or video, then select it to inspect and prepare it.")
                )
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
        }
        .onAppear { selectFirstIfNeeded() }
        .onChange(of: imported.map(\.id)) { _, _ in selectFirstIfNeeded() }
    }

    private func selectFirstIfNeeded() {
        if let selectedID, imported.contains(where: { $0.id == selectedID }) { return }
        selectedID = imported.first?.id
    }
}

private struct WallpaperStudioEditor: View {
    let wallpaper: Wallpaper
    @EnvironmentObject private var library: WallpaperLibrary
    @EnvironmentObject private var engine: WallpaperEngine
    @EnvironmentObject private var displays: DisplayManager
    @State private var report: WallpaperAssetReport?
    @State private var inspectionError: String?
    @State private var isInspecting = true
    @State private var displayID = ""
    @State private var scalingMode: WallpaperScalingMode = .fill
    @State private var loopStart: Double
    @State private var loopEnd: Double
    @State private var exportError: String?

    init(wallpaper: Wallpaper) {
        self.wallpaper = wallpaper
        _loopStart = State(initialValue: wallpaper.loopStart ?? 0)
        _loopEnd = State(initialValue: wallpaper.loopEnd ?? 12)
    }

    private var current: Wallpaper {
        library.wallpaper(id: wallpaper.id) ?? wallpaper
    }

    private var selectedDisplay: DisplayProfile? {
        displays.displays.first { $0.id == displayID }
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 22) {
                HStack(alignment: .firstTextBaseline) {
                    VStack(alignment: .leading, spacing: 4) {
                        Text(current.title).font(.largeTitle.bold())
                        Text(current.kind.rawValue).foregroundStyle(.secondary)
                    }
                    Spacer()
                    validationBadge
                }

                WallpaperMediaView(wallpaper: current, playbackRate: current.playbackRate)
                    .aspectRatio(16 / 9, contentMode: .fit)
                    .frame(maxWidth: .infinity)
                    .clipShape(RoundedRectangle(cornerRadius: 18, style: .continuous))

                inspectionPanel

                if current.kind == .animated {
                    motionPanel
                }

                displayPanel

                HStack {
                    if current.kind == .animated {
                        Button("Export Poster Frame…") { exportPosterFrame() }
                    }
                    Spacer()
                    Button("Apply to \(selectedDisplay?.name ?? "Display")") {
                        guard let display = selectedDisplay else { return }
                        engine.apply(current, to: display, scalingMode: scalingMode, displayManager: displays)
                    }
                    .buttonStyle(.borderedProminent)
                    .controlSize(.large)
                    .disabled(selectedDisplay == nil)
                }
            }
            .padding(28)
            .frame(maxWidth: 880)
            .frame(maxWidth: .infinity)
        }
        .task(id: wallpaper.id) { await inspect() }
        .onAppear {
            if displayID.isEmpty { displayID = displays.displays.first?.id ?? "" }
        }
        .alert("Export Failed", isPresented: Binding(
            get: { exportError != nil },
            set: { if !$0 { exportError = nil } }
        )) {
            Button("OK", role: .cancel) { exportError = nil }
        } message: {
            Text(exportError ?? "The poster frame could not be exported.")
        }
    }

    @ViewBuilder
    private var validationBadge: some View {
        if isInspecting {
            ProgressView().controlSize(.small)
        } else if report?.isReady == true {
            Label("Ready", systemImage: "checkmark.seal.fill")
                .foregroundStyle(.green)
        } else {
            Label("Review", systemImage: "exclamationmark.triangle.fill")
                .foregroundStyle(.orange)
        }
    }

    private var inspectionPanel: some View {
        GroupBox("Asset Inspection") {
            VStack(alignment: .leading, spacing: 10) {
                if let report {
                    LabeledContent("Resolution", value: report.resolution)
                    LabeledContent("File size", value: report.fileSizeLabel)
                    if let duration = report.durationLabel {
                        LabeledContent("Duration", value: duration)
                    }
                    if let codec = report.codec {
                        LabeledContent("Format", value: codec)
                    }
                    if report.warnings.isEmpty {
                        Label("No compatibility warnings", systemImage: "checkmark.circle")
                            .foregroundStyle(.green)
                    } else {
                        ForEach(report.warnings, id: \.self) { warning in
                            Label(warning, systemImage: "exclamationmark.triangle")
                                .foregroundStyle(.secondary)
                        }
                    }
                } else if let inspectionError {
                    Label(inspectionError, systemImage: "xmark.octagon")
                        .foregroundStyle(.red)
                } else {
                    ProgressView("Inspecting media…")
                }
            }
            .padding(.top, 5)
        }
    }

    private var motionPanel: some View {
        GroupBox("Loop and Motion") {
            VStack(alignment: .leading, spacing: 14) {
                LabeledContent("Playback speed", value: String(format: "%.2f×", current.playbackRate))
                Slider(value: Binding(
                    get: { Double(current.playbackRate) },
                    set: {
                        let rate = Float($0)
                        library.setPlaybackRate(rate, for: current)
                        engine.setRate(rate, for: current.id)
                    }
                ), in: 0.25...2, step: 0.05)

                if let duration = report?.duration, duration >= 0.5 {
                    LabeledContent("Loop start", value: timeLabel(loopStart))
                    Slider(value: $loopStart, in: 0...max(0, min(loopEnd - 0.25, duration - 0.25)), step: 0.05)
                    LabeledContent("Loop end", value: timeLabel(loopEnd))
                    Slider(value: $loopEnd, in: min(max(loopStart + 0.25, 0.25), duration)...duration, step: 0.05)
                    HStack {
                        Button("Use Full Video") {
                            loopStart = 0
                            loopEnd = duration
                            library.setLoopRange(start: nil, end: nil, for: current)
                        }
                        Spacer()
                        Button("Save Loop") {
                            library.setLoopRange(start: loopStart, end: loopEnd, for: current)
                        }
                        .buttonStyle(.borderedProminent)
                    }
                }
            }
            .padding(.top, 5)
        }
    }

    private var displayPanel: some View {
        GroupBox("Display Preview") {
            VStack(alignment: .leading, spacing: 12) {
                Picker("Display", selection: $displayID) {
                    ForEach(displays.displays) { display in
                        Text("\(display.name) · \(display.resolutionLabel)").tag(display.id)
                    }
                }
                Picker("Presentation", selection: $scalingMode) {
                    ForEach(WallpaperScalingMode.allCases) { mode in
                        Text(mode.rawValue).tag(mode)
                    }
                }
                .pickerStyle(.segmented)
            }
            .padding(.top, 5)
        }
    }

    @MainActor
    private func inspect() async {
        isInspecting = true
        inspectionError = nil
        do {
            let result = try await WallpaperAssetInspector.inspect(current)
            report = result
            if let duration = result.duration {
                loopStart = min(max(current.loopStart ?? 0, 0), max(duration - 0.25, 0))
                loopEnd = min(max(current.loopEnd ?? duration, loopStart + 0.25), duration)
            }
        } catch {
            inspectionError = error.localizedDescription
            report = nil
        }
        isInspecting = false
    }

    private func timeLabel(_ seconds: Double) -> String {
        String(format: "%.2f s", seconds)
    }

    private func exportPosterFrame() {
        guard let url = current.sourceURL else { return }
        let generator = AVAssetImageGenerator(asset: AVURLAsset(url: url))
        generator.appliesPreferredTrackTransform = true
        do {
            let image = try generator.copyCGImage(
                at: CMTime(seconds: loopStart, preferredTimescale: 600),
                actualTime: nil
            )
            let representation = NSBitmapImageRep(cgImage: image)
            guard let data = representation.representation(using: .jpeg, properties: [.compressionFactor: 0.95]) else {
                throw PosterFailure.encoding
            }
            let panel = NSSavePanel()
            panel.allowedContentTypes = [.jpeg]
            panel.nameFieldStringValue = "\(current.title)-Poster.jpg"
            guard panel.runModal() == .OK, let destination = panel.url else { return }
            try data.write(to: destination, options: .atomic)
        } catch {
            exportError = error.localizedDescription
        }
    }
}

private enum PosterFailure: LocalizedError {
    case encoding
    var errorDescription: String? { "Aether could not encode the poster frame." }
}
