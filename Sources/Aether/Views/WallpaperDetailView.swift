import SwiftUI
import AppKit

struct WallpaperDetailView: View {
    let wallpaper: Wallpaper
    @State private var downloadTask: Task<Void, Never>?
    @EnvironmentObject private var library: WallpaperLibrary
    @EnvironmentObject private var engine: WallpaperEngine
    @EnvironmentObject private var displays: DisplayManager
    @State private var displayID = ""
    @State private var scalingMode: WallpaperScalingMode = .fill
    @State private var showingRename = false
    @State private var showingDeleteConfirmation = false
    @State private var editedName = ""
    @State private var crop = CropPosition.center
    private var preview: Wallpaper { var item = current; item.cropPosition = crop; return item }

    private var current: Wallpaper {
        library.wallpaper(id: wallpaper.id) ?? wallpaper
    }

    private var selectedDisplay: DisplayProfile? {
        displays.displays.first { $0.id == displayID }
    }

    enum InspectorTab: String, CaseIterable, Identifiable {
        case display = "Display", living = "Effects", info = "Details"
        var id: Self { self }
    }
    @State private var tab: InspectorTab = .display
    var body: some View {
        GeometryReader { geometry in
        VStack(spacing: 0) {
        HStack {
            Spacer()
            PanelCloseButton { library.selection = nil }
        }
        .padding(.horizontal, 12).padding(.top, 10)
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                previewBox(panelHeight: geometry.size.height)
                titleBlock
                actionRow
                if current.remoteAsset != nil { WallpaperQuickRating(wallpaper: current) }
                downloadStatus
                let shownOn = displays.displays.filter { engine.assignments[$0.id]?.wallpaperID == current.id }.map(\.name)
                if !shownOn.isEmpty {
                    Label("Showing on \(shownOn.joined(separator: ", "))", systemImage: "circle.fill")
                        .font(.callout)
                        .foregroundStyle(AetherTheme.live)
                        .symbolRenderingMode(.monochrome)
                        .imageScale(.small)
                        .fixedSize(horizontal: false, vertical: true)
                }
                AetherSegmented("Section", selection: $tab, options: InspectorTab.allCases) {
                    LocalizedStringKey($0.rawValue)
                }
                switch tab {
                case .display: displayTab
                case .living: livingTab
                case .info: infoTab
                }
                // In a short panel it takes its place below the tabs instead of covering them.
                if WallpaperDetailLayout.isShort(panelHeight: geometry.size.height) {
                    removeButton.padding(.horizontal, -16)
                }
            }
            .padding(16)
        }
        if !WallpaperDetailLayout.isShort(panelHeight: geometry.size.height) { removeButton }
        }
        }
        .contentShape(Rectangle())
        .background(Button("") { library.selection = nil }.keyboardShortcut(.cancelAction).hidden().accessibilityHidden(true))
        .onAppear {
            if displayID.isEmpty { displayID = displays.displays.first?.id ?? "" }
            loadDisplayCrop()
        }
        .onChange(of: displayID) { _, _ in loadDisplayCrop() }
        .onChange(of: wallpaper.id) { _, _ in loadDisplayCrop() }
        .onChange(of: displays.displays) { _, available in
            if !available.contains(where: { $0.id == displayID }) {
                displayID = available.first?.id ?? ""
            }
        }
        .alert("Rename Wallpaper", isPresented: $showingRename) {
            TextField("Name", text: $editedName)
            Button("Cancel", role: .cancel) { }
            Button("Rename") { library.rename(current, to: editedName) }
        }
        .confirmationDialog(
            "Delete \(current.title)?",
            isPresented: $showingDeleteConfirmation,
            titleVisibility: .visible
        ) {
            Button("Delete Wallpaper", role: .destructive) {
                do {
                    try library.delete(current)
                    engine.removeAssignments(for: current.id)
                } catch { library.operationError = error.localizedDescription }
            }
            Button("Cancel", role: .cancel) { }
        } message: {
            Text(LocalizedStringKey(current.remoteAsset == nil ? "The imported copy moves to Trash. Your original source file is preserved." : "The protected download is deleted. You can download it again from the library."))
        }
    }


    // MARK: Inspector parts

    @ViewBuilder private var removeButton: some View {
        if current.sourceURL != nil {
            Button(role: .destructive) {
                showingDeleteConfirmation = true
            } label: {
                Label(current.remoteAsset == nil ? "Delete Wallpaper" : "Remove Download", systemImage: "trash")
                    .frame(maxWidth: .infinity)
            }
            .buttonStyle(.bordered)
            .tint(.red)
            .controlSize(.large)
            .padding(.horizontal, 16).padding(.vertical, 12)
            .help(current.remoteAsset == nil ? "Move the imported copy to the Trash" : "Remove the downloaded file; you can download it again at any time")
        }
    }

    private func previewBox(panelHeight: CGFloat) -> some View {
        // The black backing, corners and controls belong to the display-shaped box.
        WallpaperMediaView(wallpaper: preview, scalingMode: scalingMode,
                           living: engine.livingScene, depthAllowed: engine.isDepthEnabled(for: current.id))
            .aspectRatio(selectedDisplay?.aspectRatio ?? (16.0 / 9.0), contentMode: .fit)
            .background(.black)
            .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).strokeBorder(.white.opacity(0.12)))
            .overlay(alignment: .topLeading) {
                WallpaperDownloadButton(wallpaper: preview, displayID: displayID, scalingMode: scalingMode, crop: crop).padding(8)
            }
            .frame(maxHeight: WallpaperDetailLayout.previewMaxHeight(panelHeight: panelHeight))
            .frame(maxWidth: .infinity)
    }

    private var titleBlock: some View {
        VStack(alignment: .leading, spacing: 3) {
            HStack(alignment: .firstTextBaseline, spacing: 6) {
                Text(current.title).font(.title3.bold())
                    .lineLimit(2).truncationMode(.middle).help(current.title)
                if current.sourceURL != nil, current.canEditMetadata {
                    Button {
                        editedName = current.title
                        showingRename = true
                    } label: { Image(systemName: "pencil") }
                    .buttonStyle(.borderless)
                    .help("Rename")
                    .accessibilityLabel("Rename")
                }
            }
            Text(([current.category.localizedBrowsingTitle]
                  + (current.fanArt == nil ? [] : [String(localized: "Fan art")])
                  + [current.creditedAuthor ?? String(localized: "Your import"), current.resolution]).joined(separator: " · "))
                // Stronger than .secondary: over the panel's glass it was hard to read (#45).
                .font(.callout).foregroundStyle(Color.primary.opacity(0.78))
                .lineLimit(2)
        }
    }

    private var actionRow: some View {
        HStack(spacing: 8) {
            Button {
                guard let display = selectedDisplay else { return }
                apply(to: [display])
            } label: {
                Text(applyTitle)
                    .lineLimit(1)
                    .frame(maxWidth: .infinity)
            }
            .buttonStyle(RibbonButtonStyle())
            .keyboardShortcut(.return, modifiers: .command)
            .disabled(isAppliedAsShown)
            .help(selectedDisplay.map { "Show this wallpaper on \($0.name) (⌘↩)" } ?? "Choose a display")
            .disabled(!canApply || selectedDisplay == nil)

            Button { tryOut() } label: { Image(systemName: "timer") }
                .buttonStyle(GlassIconButtonStyle())
                .keyboardShortcut("t", modifiers: .command)
                .help("Try for 15 seconds, then keep it or go back (⌘T)")
                .accessibilityLabel("Try for 15 Seconds")
                .disabled(!canApply || selectedDisplay == nil || engine.trial?.wallpaperID == current.id)

            Button { library.quickLook = current } label: { Image(systemName: "eye") }
                .buttonStyle(GlassIconButtonStyle())
                .help("Quick Look: see it full size (Space or ⌘Y)")
                .accessibilityLabel("Quick Look")

            Button { library.toggleFavorite(current) } label: {
                Image(systemName: current.isFavorite ? "heart.fill" : "heart")
                    .foregroundStyle(current.isFavorite ? AetherTheme.orchid : Color.primary)
            }
            .buttonStyle(GlassIconButtonStyle())
            .help(current.isFavorite ? "Remove Favorite" : "Add Favorite")
            .accessibilityLabel(Text(LocalizedStringKey(current.isFavorite ? "Remove Favorite" : "Add Favorite")))
        }
    }

    /// Supporters download the original, everyone else the copy with the watermark.
    private func downloadBytes(_ asset: RemoteWallpaperAsset) -> Int64 {
        PurchaseStore.shared.isWatermarkRemoved ? asset.clean?.byteCount ?? asset.byteCount : asset.byteCount
    }

    @ViewBuilder private var downloadStatus: some View {
        if library.downloadingID == current.id {
            ProgressView(value: library.downloadProgress).tint(AetherTheme.violet)
            HStack {
                Text("Downloading \(Int(library.downloadProgress * 100))%")
                Spacer()
                Button("Cancel") { downloadTask?.cancel() }
            }.font(.caption)
        } else if current.playableURL == nil, let asset = current.remoteAsset {
            Text("\(ByteCountFormatter.string(fromByteCount: downloadBytes(asset), countStyle: .file)) download · Saved for offline playback")
                .font(.caption).foregroundStyle(.secondary)
        }
    }

    private var displayTab: some View {
        VStack(alignment: .leading, spacing: 12) {
            if displays.displays.count > 1 {
                DisplayMapPicker(selection: $displayID)
                Picker("Display", selection: $displayID) {
                    ForEach(displays.displays) { display in Text(display.name).tag(display.id) }
                }
            }
            if let display = selectedDisplay {
                LabeledContent("Your display", value: display.resolutionLabel)
                if let variant = current.bestVariant(for: display) {
                    LabeledContent("Best version", value: variant.label)
                }
                if display.isPortrait {
                    Text("Portrait display: Fit shows the whole image; Fill crops the sides of landscape artwork.")
                        .font(.caption).foregroundStyle(.secondary)
                }
            }
            LabeledContent("Scaling") {
                AetherSegmented("Scaling", selection: $scalingMode, options: WallpaperScalingMode.allCases) {
                    LocalizedStringKey($0.rawValue)
                }
                .frame(maxWidth: 160)
            }
            if scalingMode == .fill { CropControls(position: $crop) }
            if displays.displays.count > 1 {
                Button { apply(to: displays.displays) } label: {
                    Label("Apply to All Displays", systemImage: "rectangle.on.rectangle").frame(maxWidth: .infinity)
                }
                .buttonStyle(.bordered)
                .keyboardShortcut(.return, modifiers: [.command, .shift])
                .help("Use this wallpaper on every connected display (⇧⌘↩)")
                .disabled(!canApply)
                if !current.usesScene {
                    Button { span() } label: {
                        Label("Span Across Displays", systemImage: "rectangle.split.3x1").frame(maxWidth: .infinity)
                    }
                    .buttonStyle(.bordered)
                    .help("Spread one picture or video across all displays, following their arrangement")
                    .disabled(!canApply)
                }
            }
        }
    }

    private func living<T>(_ key: WritableKeyPath<LivingSceneSettings, T>) -> Binding<T> {
        Binding(
            get: { engine.livingScene[keyPath: key] },
            set: { value in
                var settings = engine.livingScene
                settings[keyPath: key] = value
                engine.setLivingScene(settings, library: library, displayManager: displays)
            }
        )
    }

    private var livingTab: some View {
        VStack(alignment: .leading, spacing: 12) {
            if current.kind == .staticImage {
                Toggle(isOn: Binding(
                    get: { engine.livingScene.depthEnabled && engine.isDepthEnabled(for: current.id) },
                    set: { on in
                        if on && !engine.livingScene.depthEnabled {
                            var settings = engine.livingScene
                            settings.depthEnabled = true
                            engine.setLivingScene(settings, library: library, displayManager: displays)
                        }
                        engine.setDepth(on, for: current.id)
                    }
                )) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("3D depth")
                        Text("The picture shifts gently with your pointer").font(.caption).foregroundStyle(.secondary)
                    }
                }
                .toggleStyle(AuroraToggleStyle())
                Divider()
            }
            Text("These apply to every wallpaper").font(.caption).foregroundStyle(.secondary)
            if current.kind == .animated {
                Toggle(isOn: living(\.effectsOnVideos)) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Show on video wallpapers")
                        Text("The trail, light, rings and clock over videos").font(.caption).foregroundStyle(.secondary)
                    }
                }
                .toggleStyle(AuroraToggleStyle())
            }
            Group {
                Toggle(isOn: living(\.trailEnabled)) { Text("Cursor trail") }
                    .toggleStyle(AuroraToggleStyle())
                if engine.livingScene.trailEnabled {
                    Picker("Trail colors", selection: living(\.trailStyle)) {
                        ForEach(TrailStyle.allCases) { style in Text(LocalizedStringKey(style.rawValue)).tag(style) }
                    }
                }
                Toggle(isOn: living(\.pointerLight)) { Text("Light that follows the pointer") }
                    .toggleStyle(AuroraToggleStyle())
                Toggle(isOn: living(\.clickRipples)) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Water rings when you click")
                        Text("On the empty desktop, not on windows").font(.caption).foregroundStyle(.secondary)
                    }
                }
                .toggleStyle(AuroraToggleStyle())
                Toggle(isOn: living(\.clock.isEnabled)) { Text("Clock") }
                    .toggleStyle(AuroraToggleStyle())
                if engine.livingScene.clock.isEnabled {
                    clockSection
                }
            }
            .disabled(current.kind == .animated && !engine.livingScene.effectsOnVideos)
            if current.playableURL != nil {
                Divider()
                ColorLookEditor(wallpaper: current)
                SceneLayerEditor(wallpaper: current)
            }
        }
    }

    /// One clock for every wallpaper. A Scene can bring its artist's design, which you can swap for yours.
    @ViewBuilder private var clockSection: some View {
        if current.authorClock != nil && engine.usesArtistClock(for: current.id) {
            HStack {
                Label("Showing the artist’s clock design", systemImage: "paintbrush.pointed")
                    .font(.caption).foregroundStyle(.secondary)
                Spacer()
                Button("Use My Clock") { engine.setUsesArtistClock(false, for: current.id) }
                    .controlSize(.small)
            }
        } else {
            HStack {
                Text("The same clock on every wallpaper").font(.caption).foregroundStyle(.secondary)
                Spacer()
                ClockPresetMenu(clock: living(\.clock)).fixedSize()
            }
            ClockDesignControls(clock: living(\.clock), showsBehindSubject: current.kind == .staticImage)
            if displays.displays.count > 1 {
                ForEach(displays.displays) { display in
                    Picker(String(localized: "Position on \(display.name)"), selection: placementBinding(for: display.id)) {
                        Text("Same as above").tag(Optional<ClockPlacement>.none)
                        ForEach(ClockPlacement.allCases) { place in
                            Text(LocalizedStringKey(place.rawValue)).tag(Optional(place))
                        }
                    }
                }
            }
            if current.authorClock != nil {
                Button("Use the Artist’s Clock Again") { engine.setUsesArtistClock(true, for: current.id) }
                    .controlSize(.small)
            }
        }
    }

    private func placementBinding(for displayID: String) -> Binding<ClockPlacement?> {
        Binding(
            get: { engine.livingScene.clockPlacementByDisplay[displayID] },
            set: { value in
                var settings = engine.livingScene
                settings.clockPlacementByDisplay[displayID] = value
                engine.setLivingScene(settings, library: library, displayManager: displays)
            }
        )
    }

    private var infoTab: some View {
        VStack(alignment: .leading, spacing: 12) {
            if current.remoteAsset != nil {
                LabeledContent("Artist") {
                    HStack(spacing: 8) {
                        Button {
                            library.navigationRequest = .author(current.displayAuthor)
                            library.selection = nil
                        } label: { Text(current.displayAuthor).underline() }
                        .aetherLink()
                        .help("See all wallpapers by \(current.displayAuthor)")
                        if let site = current.authorURL {
                            Link(destination: site) { Image(systemName: "safari") }
                                .aetherLink()
                                .help("Artist’s website: \(site.host ?? site.absoluteString)")
                        }
                    }
                }
            } else {
                LabeledContent("Artist", value: current.creditedAuthor ?? String(localized: "You"))
            }
            if let fanArt = current.fanArt {
                LabeledContent("Fan art") {
                    Text(fanArt.statement)
                        .fixedSize(horizontal: false, vertical: true)
                        .textSelection(.enabled)
                }
            }
            WallpaperCommunityControls(wallpaper: current, includesRating: false)
            if current.canEditMetadata {
                WallpaperTagsEditor(wallpaper: current)
                Picker("Category", selection: Binding(
                    get: { current.category.browsingCategory },
                    set: { library.setCategory($0, for: current) }
                )) {
                    ForEach(WallpaperCategory.browsingCategories) { category in
                        Label(category.localizedBrowsingTitle, systemImage: category.symbol).tag(category)
                    }
                }
            } else {
                LabeledContent("Tags", value: current.displayTags.isEmpty ? String(localized: "No tags") : current.displayTags.joined(separator: ", "))
                LabeledContent("Category", value: current.category.localizedBrowsingTitle)
            }
            LabeledContent("Type") { Text(LocalizedStringKey(current.kind.rawValue)) }
            if current.kind == .animated { PlaybackSpeedControl(wallpaper: current) }
            if current.previewResource != nil, let variant = current.variants.first {
                Text("Preview picture, \(variant.pixelWidth) × \(variant.pixelHeight). It may look soft on large, sharp displays.")
                    .font(.caption).foregroundStyle(.secondary)
            }
        }
    }

    /// "Applied" when this wallpaper already shows on the chosen display with these settings.
    private var isAppliedAsShown: Bool {
        guard let display = selectedDisplay, let assignment = engine.assignments[display.id],
              assignment.wallpaperID == current.id else { return false }
        return assignment.scalingMode == scalingMode && (assignment.cropPosition ?? .center) == crop
    }

    private var isOnSelectedDisplay: Bool {
        guard let display = selectedDisplay else { return false }
        return engine.assignments[display.id]?.wallpaperID == current.id
    }

    private var applyTitle: String {
        if current.playableURL == nil { return String(localized: "Download & Apply") }
        if isAppliedAsShown { return String(localized: "Applied") }
        if isOnSelectedDisplay { return String(localized: "Apply Changes") }
        return String(localized: "Apply")
    }

    private var canApply: Bool {
        (current.playableURL != nil || current.remoteAsset != nil) && library.downloadingID == nil
    }

    /// Applies with the current presentation and crop; downloads first if needed.
    private func apply(to targets: [DisplayProfile]) {
        guard !targets.isEmpty else { return }
        ReviewPrompt.noteApply()
        if current.playableURL != nil {
            for display in targets {
                engine.apply(current, to: display, scalingMode: scalingMode, displayManager: displays, cropPosition: crop, byUser: true)
            }
        } else {
            let item = current
            downloadTask = Task {
                if let downloaded = await library.downloadWallpaper(item), !Task.isCancelled {
                    for display in targets {
                        engine.apply(downloaded, to: display, scalingMode: scalingMode, displayManager: displays, cropPosition: crop, byUser: true)
                    }
                }
                downloadTask = nil
            }
        }
    }

    /// Shows the wallpaper briefly on the selected display; downloads first if needed.
    private func tryOut() {
        guard let display = selectedDisplay else { return }
        let start: (Wallpaper) -> Void = { item in
            engine.startTrial(item, on: [display], scalingMode: scalingMode, cropPosition: crop,
                              library: library, displayManager: displays)
        }
        if current.playableURL != nil { start(current); return }
        let item = current
        downloadTask = Task {
            if let downloaded = await library.downloadWallpaper(item), !Task.isCancelled { start(downloaded) }
            downloadTask = nil
        }
    }

    /// Downloads first if needed, then spreads the image across the display arrangement.
    private func span() {
        if current.playableURL != nil {
            engine.applySpanned(current, displayManager: displays, byUser: true)
        } else {
            let item = current
            downloadTask = Task {
                if let downloaded = await library.downloadWallpaper(item), !Task.isCancelled {
                    engine.applySpanned(downloaded, displayManager: displays, byUser: true)
                }
                downloadTask = nil
            }
        }
    }

    private func loadDisplayCrop() {
        guard let assignment = engine.assignments[displayID], assignment.wallpaperID == current.id else {
            crop = current.focusPoint ?? .center; scalingMode = .fill; return
        }
        crop = assignment.cropPosition ?? current.focusPoint ?? .center
        scalingMode = assignment.scalingMode
    }
}


enum WallpaperDetailLayout {
    /// Taller previews when the panel has room; never more than ~40% of the panel.
    static func previewMaxHeight(panelHeight: CGFloat) -> CGFloat {
        if isShort(panelHeight: panelHeight) { return min(140, max(110, panelHeight * 0.3)) }
        return min(340, max(110, panelHeight * 0.38))
    }
    /// Shorter than any window could be before 0.67: a MacBook screen with "Larger Text".
    static func isShort(panelHeight: CGFloat) -> Bool { panelHeight < 500 }
}
