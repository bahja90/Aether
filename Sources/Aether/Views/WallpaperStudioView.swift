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
        GeometryReader { geometry in
            if geometry.size.width < AppLayout.studioSidebarBreakpoint {
                VStack(spacing: 0) {
                    HStack {
                        Picker("Wallpaper", selection: $selectedID) {
                            Text("Choose a wallpaper").tag(Optional<UUID>.none)
                            ForEach(imported) { wallpaper in
                                Text(wallpaper.title).tag(Optional(wallpaper.id))
                            }
                        }
                        .frame(maxWidth: .infinity)
                        .lineLimit(1)
                        .truncationMode(.middle)
                        Button { library.presentImporter = true } label: {
                            Label("Import", systemImage: "plus")
                        }
                    }
                    .padding(16)
                    Divider()
                    editor
                }
            } else {
                wideWorkspace
            }
        }
        .onAppear { selectFirstIfNeeded() }
        .onChange(of: imported.map(\.id)) { _, _ in selectFirstIfNeeded() }
    }

    private var wideWorkspace: some View {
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

            editor
        }
    }

    @ViewBuilder
    private var editor: some View {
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
    @State private var interpolationStatus = "Standard playback"
    @State private var report: WallpaperAssetReport?
    @State private var inspectionError: String?
    @State private var isInspecting = true
    @State private var displayID = ""
    @State private var scalingMode: WallpaperScalingMode = .fill
    @State private var loopStart: Double
    @State private var loopEnd: Double
    @State private var exportError: String?
    @State private var isExporting = false
    @State private var crop = CropPosition.center
    @State private var previewLoop: ClosedRange<Double>?
    private var preview: Wallpaper {
        var item = current
        item.cropPosition = crop
        if let previewLoop { item.loopStart = previewLoop.lowerBound; item.loopEnd = previewLoop.upperBound }
        return item
    }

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
                VStack(alignment: .leading, spacing: 10) {
                        Text(current.title)
                            .font(.title2.bold())
                            .lineLimit(2)
                            .truncationMode(.middle)
                            .help(current.title)
                        Text(current.kind.rawValue).foregroundStyle(.secondary)
                    validationBadge
                }

                WallpaperMediaView(wallpaper: preview, playbackRate: current.playbackRate, scalingMode: scalingMode,
                    onInterpolationStatus: { message in
                        Task { @MainActor in interpolationStatus = message }
                    })
                    .aspectRatio(selectedDisplay?.aspectRatio ?? (16.0 / 9.0), contentMode: .fit)
                    .frame(maxHeight: 420)
                    .frame(maxWidth: .infinity)
                    .background(.black)
                    .clipShape(RoundedRectangle(cornerRadius: 18, style: .continuous))

                inspectionPanel

                if current.kind == .staticImage { SceneLayerEditor(wallpaper: current) }

                if current.kind == .animated {
                    motionPanel
                }

                displayPanel
                if scalingMode == .fill { CropControls(position: $crop) }
            }
            .padding(28)
            .frame(maxWidth: 880)
            .frame(maxWidth: .infinity)
        }
        .safeAreaInset(edge: .bottom, spacing: 0) {
                ViewThatFits(in: .horizontal) {
                    HStack(spacing: 16) {
                        exportButton
                        Spacer(minLength: 16)
                        applyButton
                    }
                    VStack(alignment: .trailing, spacing: 10) {
                        applyButton
                        exportButton
                    }
                }
                .padding(16)
                .background(.bar)
        }
        .task(id: wallpaper.id) { await inspect() }
        .onChange(of: displayID) { _, _ in
            if let assignment = engine.assignments[displayID], assignment.wallpaperID == current.id {
                crop = assignment.cropPosition ?? .center
                scalingMode = assignment.scalingMode
            } else { crop = .center }
        }
        .onChange(of: displays.displays) { _, available in
            if !available.contains(where: { $0.id == displayID }) {
                displayID = available.first?.id ?? ""
            }
        }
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

    @ViewBuilder private var exportButton: some View {
        if current.kind == .animated {
            Button(isExporting ? "Exporting…" : "Export Poster Frame…") {
                Task { await exportPosterFrame() }
            }
            .disabled(isExporting || isInspecting || inspectionError != nil)
        }
    }

    private var applyButton: some View {
        Button {
            guard let display = selectedDisplay else { return }
            engine.apply(current, to: display, scalingMode: scalingMode, displayManager: displays, cropPosition: crop)
        } label: {
            Text("Apply Wallpaper").lineLimit(1)
        }
        .help("Apply to \(selectedDisplay?.name ?? "Display")")
        .buttonStyle(.borderedProminent)
        .controlSize(.large)
        .disabled(selectedDisplay == nil || isInspecting || inspectionError != nil)
    }

    @ViewBuilder
    private var validationBadge: some View {
        if isInspecting {
            ProgressView().controlSize(.small)
        } else if report?.isReady == true {
            Label("Ready", systemImage: "checkmark.seal.fill")
                .foregroundStyle(.green)
        } else {
            Label("Recommendations", systemImage: "exclamationmark.triangle.fill")
                .foregroundStyle(.orange)
                .font(.callout)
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
                    if let fps = report.nominalFrameRate {
                        LabeledContent("Source frame rate", value: String(format: "%.2f fps", fps))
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

                if let fps = report?.estimatedFrameRate(at: current.playbackRate) {
                    LabeledContent("Source frames at this speed", value: String(format: "%.1f per second", fps))
                    if current.playbackRate < 1 && fps < 24 {
                        Label("Standard playback holds each source frame longer. Aether prepares an interpolated copy when this Mac and video are supported.", systemImage: "info.circle")
                            .font(.caption).foregroundStyle(.secondary)
                    }
                }
                Text(interpolationStatus)
                    .font(.caption).foregroundStyle(.secondary)
                Text("Smooth slow motion is prepared automatically for supported, muted SDR video loops up to 30 seconds. Preparation uses a local cache; your original file stays unchanged.")
                    .font(.caption).foregroundStyle(.secondary)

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
                            refreshAppliedWallpaper()
                        }
                        Spacer()
                        Button("Save Loop") {
                            library.setLoopRange(start: loopStart, end: loopEnd, for: current)
                            refreshAppliedWallpaper()
                        }
                        .buttonStyle(.borderedProminent)
                    }
                    Button(previewLoop == nil ? "Preview Loop and Inspect Seam" : "Stop Draft Preview") {
                        previewLoop = previewLoop == nil ? loopStart...loopEnd : nil
                    }
                    Text("Preview does not save the loop or change the desktop. A smooth loop depends on matching start/end imagery; this does not generate missing frames.")
                        .font(.caption).foregroundStyle(.secondary)
                    if let range = previewLoop, let url = current.sourceURL {
                        LoopSeamView(url: url, range: range)
                    }
                }
            }
            .padding(.top, 5)
        }
        .onChange(of: loopStart) { _, _ in previewLoop = nil }
        .onChange(of: loopEnd) { _, _ in previewLoop = nil }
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

    private func refreshAppliedWallpaper() {
        let targets = Array(engine.assignments.values).filter { $0.wallpaperID == current.id }
        for assignment in targets {
            guard let display = displays.displays.first(where: { $0.id == assignment.displayID }) else { continue }
            engine.apply(current, to: display, scalingMode: assignment.scalingMode, displayManager: displays)
        }
    }

    private func timeLabel(_ seconds: Double) -> String {
        String(format: "%.2f s", seconds)
    }

    @MainActor
    private func exportPosterFrame() async {
        guard let url = current.sourceURL else { return }
        guard !isExporting else { return }
        isExporting = true
        defer { isExporting = false }
        let generator = AVAssetImageGenerator(asset: AVURLAsset(url: url))
        generator.appliesPreferredTrackTransform = true
        do {
            let result = try await generator.image(at: CMTime(seconds: loopStart, preferredTimescale: 600))
            let poster = current.requiresWatermark && !PurchaseStore.shared.isWatermarkRemoved
                ? try WallpaperWatermarkView.posterCopy(of: result.image) : result.image
            let representation = NSBitmapImageRep(cgImage: poster)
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

