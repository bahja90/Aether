import AppKit
import ImageIO
import AVFoundation
import SwiftUI
import UniformTypeIdentifiers

struct WallpaperStudioView: View {
    @EnvironmentObject private var library: WallpaperLibrary
    @State private var selectedID: UUID?

    private var imported: [Wallpaper] {
        library.wallpapers.filter { $0.sourceURL != nil && !$0.requiresWatermark }
    }

    private var selectedWallpaper: Wallpaper? {
        guard let selectedID else { return nil }
        return library.wallpaper(id: selectedID)
    }

    var body: some View {
        GeometryReader { geometry in
            if imported.isEmpty {
                VStack(spacing: 12) {
                    ContentUnavailableView("Your Studio", systemImage: "slider.horizontal.3",
                        description: Text("Import an image or video with Import Wallpaper in the sidebar. Here you can add effects and a clock design, trim loops and export it as a scene."))
                    Button("Import Wallpaper…") { library.presentImporter = true }
                        .buttonStyle(RibbonButtonStyle(compact: true))
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else if geometry.size.width < AppLayout.studioSidebarBreakpoint {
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
                    }
                    .padding(.horizontal, 28).padding(.vertical, 10)
                    Divider()
                    editor(showsTitle: false)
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
                Text("Studio")
                    .font(.title2.bold())
                    .padding(.horizontal, 16)
                    .padding(.top, 18)
                Text("Make scenes from your own images and videos.")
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
                .listStyle(.plain)
                .scrollContentBackground(.hidden)


            }
            .frame(minWidth: 220, idealWidth: 250, maxWidth: 280)

            Divider()

            editor(showsTitle: true)
        }
    }

    /// The narrow layout's menu already shows the name, so the picture gets that room.
    @ViewBuilder
    private func editor(showsTitle: Bool) -> some View {
            if let selectedWallpaper {
                WallpaperStudioEditor(wallpaper: selectedWallpaper, showsTitle: showsTitle)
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
    let showsTitle: Bool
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
    @State private var isExporting = false
    @State private var crop = CropPosition.center
    @State private var previewLoop: ClosedRange<Double>?
    @State private var authorName = ""
    @State private var sceneMessage: String?
    @State private var isExportingScene = false
    @State private var includesClip = true
    @State private var exportStep: LocalizedStringKey?
    private var preview: Wallpaper {
        var item = current
        item.cropPosition = crop
        if let previewLoop { item.loopStart = previewLoop.lowerBound; item.loopEnd = previewLoop.upperBound }
        return item
    }

    init(wallpaper: Wallpaper, showsTitle: Bool) {
        self.wallpaper = wallpaper
        self.showsTitle = showsTitle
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
                if showsTitle {
                    VStack(alignment: .leading, spacing: 10) {
                        Text(current.title)
                            .font(.title2.bold())
                            .lineLimit(2)
                            .truncationMode(.middle)
                            .help(current.title)
                        Text(LocalizedStringKey(current.kind.rawValue)).foregroundStyle(.secondary)
                        validationBadge
                    }
                } else {
                    HStack(spacing: 10) {
                        Text(LocalizedStringKey(current.kind.rawValue)).foregroundStyle(.secondary)
                        validationBadge
                    }
                }

                WallpaperMediaView(wallpaper: preview, scalingMode: scalingMode,
                                   living: designPreviewLiving, depthAllowed: engine.isDepthEnabled(for: current.id),
                                   showsClock: current.clockDesign != nil)
                    .aspectRatio(selectedDisplay?.aspectRatio ?? (16.0 / 9.0), contentMode: .fit)
                    .frame(maxHeight: 420)
                    .frame(maxWidth: .infinity)
                    .background(.black)
                    .clipShape(RoundedRectangle(cornerRadius: 18, style: .continuous))

                inspectionPanel

                SceneLayerEditor(wallpaper: current, authoring: true)
                clockDesigner
                scenePanel

                if current.kind == .animated {
                    PlaybackSpeedControl(wallpaper: current)
                    motionPanel
                }

                displayPanel
                if scalingMode == .fill { CropControls(position: $crop) }
            }
            .padding(.horizontal, 28).padding(.vertical, showsTitle ? 28 : 14)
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
        .onAppear { authorName = current.author ?? "" }
        .alert("Scene", isPresented: Binding(
            get: { sceneMessage != nil }, set: { if !$0 { sceneMessage = nil } }
        )) {
            Button("OK", role: .cancel) { sceneMessage = nil }
        } message: { Text(sceneMessage ?? "") }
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
        if current.kind == .animated && !current.requiresWatermark {
            Button(LocalizedStringKey(isExporting ? "Exporting…" : "Export Poster Frame…")) {
                Task { await exportPosterFrame() }
            }
            .disabled(isExporting || isInspecting || inspectionError != nil)
        }
    }

    private var applyButton: some View {
        Button {
            guard let display = selectedDisplay else { return }
            engine.apply(current, to: display, scalingMode: scalingMode, displayManager: displays, cropPosition: crop, byUser: true)
        } label: {
            Text("Apply Wallpaper").lineLimit(1)
        }
        .help("Apply to \(selectedDisplay?.name ?? "Display")")
        .buttonStyle(.borderedProminent)
        .controlSize(.large)
        .disabled(selectedDisplay == nil || isInspecting || inspectionError != nil)
    }

    // MARK: Scene authoring

    /// The global effects with this wallpaper's clock design switched on, for the preview.
    private var designPreviewLiving: LivingSceneSettings {
        var living = engine.livingScene
        if var design = current.clockDesign {
            design.isEnabled = true
            living.clock = design
        }
        return living
    }

    private var clockDesign: Binding<ClockSettings> {
        Binding(get: { current.clockDesign ?? ClockSettings() },
                set: { saveClockDesign($0) })
    }

    /// Saves the artist's clock design and shows it on the desktop at once if this wallpaper is there.
    private func saveClockDesign(_ design: ClockSettings?) {
        library.setClockDesign(design, for: current)
        engine.wallpaperDidChange(current, library: library, displayManager: displays)
    }

    private var clockDesigner: some View {
        GroupBox("Clock Design") {
            VStack(alignment: .leading, spacing: 10) {
                Toggle("Include a clock design with this wallpaper", isOn: Binding(
                    get: { current.clockDesign != nil },
                    set: { on in
                        var design = engine.livingScene.clock
                        design.isEnabled = true
                        saveClockDesign(on ? design : nil)
                    }
                ))
                if current.clockDesign != nil {
                    ClockPresetMenu(clock: clockDesign).fixedSize()
                    ClockDesignControls(clock: clockDesign, showsBehindSubject: current.kind == .staticImage)
                    Text(current.kind == .staticImage
                         ? "The preview above shows your clock. People who turn on the clock in Aether see your design with this wallpaper."
                         : "People who turn on the clock in Aether see your design over this video.")
                        .font(.caption).foregroundStyle(.secondary)
                }
            }
            .padding(.top, 5)
        }
    }

    private var scenePanel: some View {
        GroupBox("Share as a Scene") {
            VStack(alignment: .leading, spacing: 10) {
                Text("A scene is your picture or video plus its effects and clock, in one .aetherscene file. It holds settings only, never code, so anyone with Aether can open it safely.")
                    .font(.caption).foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
                CommitTextField("Artist name", text: $authorName,
                                savedMessage: String(localized: "Artist name saved"),
                                clearedMessage: String(localized: "Artist name removed")) { name in
                    library.setAuthor(name, for: current)
                }
                .frame(maxWidth: 440, alignment: .leading)
                submissionChecks
                Toggle("Include a 6-second preview clip", isOn: $includesClip)
                    .toggleStyle(AuroraToggleStyle())
                    .help("Records the picture with its effects (or the start of the video) so people can see the Scene move before they open it")
                HStack {
                    Button(LocalizedStringKey(isExportingScene ? "Exporting…" : "Export Scene…")) { Task { await exportScene() } }
                        .disabled(isExportingScene || isInspecting || inspectionError != nil)
                    if let exportStep {
                        ProgressView().controlSize(.small)
                        Text(exportStep).font(.caption).foregroundStyle(.secondary)
                    }
                    Link(destination: AetherLinks.submitArt) { Label("Submit to the Community", systemImage: "arrow.up.right") }
                }
            }
            .padding(.top, 5)
        }
    }

    /// The community rules, checked before submitting.
    @ViewBuilder private var submissionChecks: some View {
        if let report {
            let longSide = max(report.pixelWidth, report.pixelHeight)
            let shortSide = min(report.pixelWidth, report.pixelHeight)
            checkRow(longSide >= 3840 && shortSide >= 2160, "4K or larger (3840 × 2160)",
                     "\(report.pixelWidth) × \(report.pixelHeight): wallpapers shared with the community need 4K.")
            checkRow(report.warnings.isEmpty, "Plays smoothly on every Mac", report.warnings.first ?? "")
            checkRow(!authorName.trimmingCharacters(in: .whitespaces).isEmpty, "Credited to you", "Add your artist name.")
        }
    }

    private func checkRow(_ ok: Bool, _ title: LocalizedStringKey, _ problem: String) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 6) {
            Image(systemName: ok ? "checkmark.circle.fill" : "exclamationmark.circle")
                .foregroundStyle(ok ? Color.green : Color.orange)
            VStack(alignment: .leading, spacing: 1) {
                Text(title)
                if !ok, !problem.isEmpty { Text(problem).font(.caption).foregroundStyle(.secondary) }
            }
        }
        .font(.callout)
    }

    @MainActor
    private func exportScene() async {
        guard let media = current.sourceURL, !current.requiresWatermark else { return }
        library.setAuthor(authorName, for: current)
        let item = library.wallpaper(id: current.id) ?? current
        let panel = NSSavePanel()
        panel.allowedContentTypes = [UTType(filenameExtension: SceneArchive.fileExtension) ?? .data]
        panel.nameFieldStringValue = SceneArchive.safeName(item.title) + "." + SceneArchive.fileExtension
        guard panel.runModal() == .OK, let destination = panel.url else { return }
        isExportingScene = true
        defer { isExportingScene = false }
        let isVideo = item.kind == .animated
        let still: CGImage? = isVideo ? await WidgetBridge.videoFrame(media) : WidgetBridge.imageThumbnail(media, maximum: 1600)
        let previewData = still.flatMap(Self.jpegData)
        let manifest = SceneManifest(
            title: item.title, author: authorName.trimmingCharacters(in: .whitespacesAndNewlines),
            authorURL: nil, kind: item.kind, layers: item.effectiveSceneLayers, clock: item.clockDesign,
            depth: item.kind == .staticImage && engine.isDepthEnabled(for: item.id),
            files: [], createdWith: "Aether \(ProblemReporter.appVersion())")
        var clip: URL?
        var clipFailed = false
        if includesClip {
            exportStep = "Recording the preview clip…"
            let clipURL = FileManager.default.temporaryDirectory.appendingPathComponent("aether-clip-\(UUID().uuidString).mp4")
            do {
                if isVideo {
                    try await ScenePreviewClip.recordVideo(from: media, to: clipURL)
                } else {
                    let layers = item.effectiveSceneLayers, effect = item.sceneEffect ?? .fog
                    try await Task.detached(priority: .userInitiated) {
                        try ScenePreviewClip.recordStill(picture: media, layers: layers, effect: effect, to: clipURL)
                    }.value
                }
                if (try? SceneArchive.size(of: clipURL)) ?? 0 <= ScenePreviewClip.maximumBytes { clip = clipURL }
            } catch {
                // The Scene still exports; only the clip is left out.
                clipFailed = true
            }
        }
        defer {
            exportStep = nil
            if let clip { try? FileManager.default.removeItem(at: clip) }
        }
        exportStep = "Writing the Scene…"
        let clipToWrite = clip
        do {
            try await Task.detached(priority: .userInitiated) {
                try SceneArchive.write(manifest: manifest, media: media, preview: previewData, clip: clipToWrite, to: destination)
            }.value
            sceneMessage = clipFailed
                ? String(localized: "Scene exported without a preview clip: the clip could not be recorded. Anyone with Aether can open the Scene with Import Wallpaper.")
                : String(localized: "Scene exported. Anyone with Aether can open it with Import Wallpaper.")
        } catch {
            sceneMessage = error.localizedDescription
        }
    }

    private static func jpegData(_ image: CGImage) -> Data? {
        let data = NSMutableData()
        guard let destination = CGImageDestinationCreateWithData(data, UTType.jpeg.identifier as CFString, 1, nil) else { return nil }
        CGImageDestinationAddImage(destination, image, [kCGImageDestinationLossyCompressionQuality: 0.85] as CFDictionary)
        return CGImageDestinationFinalize(destination) ? data as Data : nil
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
        GroupBox("About This File") {
            VStack(alignment: .leading, spacing: 10) {
                if let report {
                    LabeledContent("Resolution", value: report.resolution)
                    LabeledContent("File size", value: report.fileSizeLabel)
                    if let duration = report.durationLabel {
                        LabeledContent("Duration", value: duration)
                    }
                    if report.warnings.isEmpty {
                        Label("Ready to use", systemImage: "checkmark.circle")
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
                    ProgressView("Checking the file…")
                }
            }
            .padding(.top, 5)
        }
    }

    private var motionPanel: some View {
        GroupBox("Video Loop") {
            VStack(alignment: .leading, spacing: 14) {
                if let duration = report?.duration, duration >= 0.5 {
                    LabeledContent("Loop start", value: timeLabel(loopStart))
                    AetherSlider("Loop start", value: $loopStart, in: 0...max(0, min(loopEnd - 0.25, duration - 0.25)), step: 0.05)
                    LabeledContent("Loop end", value: timeLabel(loopEnd))
                    AetherSlider("Loop end", value: $loopEnd, in: min(max(loopStart + 0.25, 0.25), duration)...duration, step: 0.05)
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
                    Button(LocalizedStringKey(previewLoop == nil ? "Preview Loop and Inspect Seam" : "Stop Draft Preview")) {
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
                LabeledContent("Presentation") {
                    AetherSegmented("Presentation", selection: $scalingMode, options: WallpaperScalingMode.allCases) {
                        LocalizedStringKey($0.rawValue)
                    }
                    .frame(maxWidth: 160)
                }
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
        guard !current.requiresWatermark, let url = current.sourceURL else { return }
        guard !isExporting else { return }
        isExporting = true
        defer { isExporting = false }
        let generator = AVAssetImageGenerator(asset: UntrustedMedia.video(url))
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

