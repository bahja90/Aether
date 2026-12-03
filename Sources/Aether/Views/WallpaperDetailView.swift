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

    var body: some View {
        GeometryReader { geometry in
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                // The black backing, corners and controls belong to the display-shaped box;
                // centring it afterwards avoids black bars when the panel is wider than the
                // height cap allows (narrow window or sheet presentation).
                WallpaperMediaView(wallpaper: preview, scalingMode: scalingMode,
                                   living: engine.livingScene, depthAllowed: engine.isDepthEnabled(for: current.id))
                    .aspectRatio(selectedDisplay?.aspectRatio ?? (16.0 / 9.0), contentMode: .fit)
                    .background(.black)
                    .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
                    .overlay(alignment: .topTrailing) {
                        Button { library.selection = nil } label: {
                            Image(systemName: "xmark")
                                .padding(7)
                                .background(.ultraThinMaterial, in: Circle())
                        }
                        .buttonStyle(.plain)
                        .padding(10)
                        .help("Close wallpaper details")
                        .accessibilityLabel("Close wallpaper details")
                    }
                    .overlay(alignment: .topLeading) {
                        WallpaperDownloadButton(wallpaper: preview, displayID: displayID, scalingMode: scalingMode, crop: crop).padding(10)
                    }
                    .frame(maxHeight: WallpaperDetailLayout.previewMaxHeight(panelHeight: geometry.size.height))
                    .frame(maxWidth: .infinity)

                VStack(alignment: .leading, spacing: 5) {
                    HStack(alignment: .firstTextBaseline, spacing: 6) {
                        Text(current.title).font(.title2.bold())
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
                    Text(current.collection.contains(current.resolution)
                         ? current.collection
                         : "\(current.collection) · \(current.resolution)")
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }

                if current.remoteAsset != nil {
                    LabeledContent("Author") {
                        HStack(spacing: 8) {
                            Button {
                                library.navigationRequest = .author(current.displayAuthor)
                                library.selection = nil
                            } label: {
                                Text(current.displayAuthor).underline()
                            }
                            .buttonStyle(.link)
                            .help("See all wallpapers by \(current.displayAuthor)")
                            if let site = current.authorURL {
                                Link(destination: site) { Image(systemName: "safari") }
                                    .help("Artist’s website: \(site.host ?? site.absoluteString)")
                            }
                        }
                    }
                } else {
                    LabeledContent("Author", value: current.displayAuthor)
                }
                Button {
                    guard let display = selectedDisplay else { return }
                    apply(to: [display])
                } label: {
                    Text(current.playableURL != nil ? "Apply Wallpaper" : "Download & Apply")
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(.borderedProminent)
                .controlSize(.large)
                .keyboardShortcut(.return, modifiers: .command)
                .help(selectedDisplay.map { "Apply to \($0.name) (⌘↩)" } ?? "Choose a display")
                .disabled(!canApply || selectedDisplay == nil)

                Button {
                    tryOut()
                } label: {
                    Label(engine.trial?.wallpaperID == current.id ? "Trying…" : "Try for 15 Seconds", systemImage: "timer")
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(.bordered)
                .keyboardShortcut("t", modifiers: .command)
                .help("Show it on your desktop for 15 seconds, then decide: Keep or Revert (⌘T)")
                .disabled(!canApply || selectedDisplay == nil || engine.trial?.wallpaperID == current.id)

                if current.sourceURL != nil {
                    Button(role: .destructive) {
                        showingDeleteConfirmation = true
                    } label: {
                        Label("Delete Wallpaper", systemImage: "trash")
                            .frame(maxWidth: .infinity)
                    }
                    .buttonStyle(.bordered)
                    .tint(.red)
                    .help(current.remoteAsset == nil ? "Move the imported copy to the Trash" : "Delete the download; you can download it again later")
                }

                let shownOn = displays.displays.filter { engine.assignments[$0.id]?.wallpaperID == current.id }.map(\.name)
                if !shownOn.isEmpty {
                    Label("Showing on \(shownOn.joined(separator: ", "))", systemImage: "checkmark.circle.fill")
                        .font(.callout)
                        .foregroundStyle(.green)
                        .fixedSize(horizontal: false, vertical: true)
                }

                if displays.displays.count > 1 {
                    Button {
                        apply(to: displays.displays)
                    } label: {
                        Label("Apply to All Displays", systemImage: "rectangle.on.rectangle")
                            .frame(maxWidth: .infinity)
                    }
                    .buttonStyle(.bordered)
                    .keyboardShortcut(.return, modifiers: [.command, .shift])
                    .help("Use this wallpaper on every connected display (⇧⌘↩)")
                    .disabled(!canApply)

                    if current.kind == .staticImage, !current.usesScene {
                        Button {
                            span()
                        } label: {
                            Label("Span Across Displays", systemImage: "rectangle.split.3x1")
                                .frame(maxWidth: .infinity)
                        }
                        .buttonStyle(.bordered)
                        .help("Spread one image across all displays, following their arrangement")
                        .disabled(!canApply)
                    }
                }

                if library.downloadingID == current.id {
                    ProgressView(value: library.downloadProgress)
                    HStack {
                        Text("Downloading \(Int(library.downloadProgress * 100))%")
                        Spacer()
                        Button("Cancel") { downloadTask?.cancel() }
                    }.font(.caption)
                } else if current.playableURL == nil, let asset = current.remoteAsset {
                    Text("\(ByteCountFormatter.string(fromByteCount: asset.byteCount, countStyle: .file)) download · Saved for offline playback")
                        .font(.caption).foregroundStyle(.secondary)
                    if current.kind == .animated {
                        Text("Poster preview · Download to play the animation")
                            .font(.caption).foregroundStyle(.secondary)
                    }
                }

                WallpaperCommunityControls(wallpaper: current)
                if current.canEditMetadata {
                    WallpaperTagsEditor(wallpaper: current)
                } else {
                    LabeledContent("Tags", value: current.displayTags.isEmpty ? "No tags" : current.displayTags.joined(separator: ", "))
                }
                if current.kind == .animated { PlaybackSpeedControl(wallpaper: current) }

                HStack {
                    Button { library.toggleFavorite(current) } label: {
                        Label(current.isFavorite ? "Favorited" : "Favorite", systemImage: current.isFavorite ? "heart.fill" : "heart")
                    }
                    .buttonStyle(.bordered)
                    Spacer()
                    Label(current.kind.rawValue, systemImage: current.kind == .animated ? "play.fill" : "photo")
                        .foregroundStyle(.secondary)
                }

                Divider()

                GroupBox("Display") {
                    VStack(alignment: .leading, spacing: 12) {
                        Text("Apply to").font(.caption).foregroundStyle(.secondary)
                        if displays.displays.count > 1 {
                            DisplayMapPicker(selection: $displayID)
                            Text("Click a display in the arrangement to choose it.")
                                .font(.caption).foregroundStyle(.secondary)
                        }
                        Picker("Apply to", selection: $displayID) {
                            ForEach(displays.displays) { display in
                                Text(display.name).tag(display.id)
                            }
                        }
                        .labelsHidden()
                        .frame(maxWidth: .infinity)
                        if let display = selectedDisplay {
                            LabeledContent("Resolution", value: display.resolutionLabel)
                            if display.isPortrait {
                                Text("Portrait display: Fit shows the whole image; Fill crops the sides of landscape artwork.")
                                    .font(.caption).foregroundStyle(.secondary)
                            }
                            if let variant = current.bestVariant(for: display) {
                                LabeledContent("Best variant", value: variant.label)
                            }
                        }
                        Text("Presentation").font(.caption).foregroundStyle(.secondary)
                        Picker("Presentation", selection: $scalingMode) {
                            ForEach(WallpaperScalingMode.allCases) { mode in
                                Text(mode.rawValue).tag(mode)
                            }
                        }
                        .pickerStyle(.segmented)
                        .labelsHidden()
                    }
                    .padding(.top, 4)
                }

                if scalingMode == .fill { CropControls(position: $crop) }

                if current.kind == .staticImage, current.playableURL != nil {
                    LivingDepthToggle(wallpaperID: current.id)
                    SceneLayerEditor(wallpaper: current)

                }

                if current.canEditMetadata {
                    Picker("Category", selection: Binding(
                        get: { current.category.browsingCategory },
                        set: { library.setCategory($0, for: current) }
                    )) {
                        ForEach(WallpaperCategory.browsingCategories) { category in
                            Label(category.localizedBrowsingTitle, systemImage: category.symbol).tag(category)
                        }
                    }
                }

                if !current.canEditMetadata {
                    LabeledContent("Category", value: current.category.localizedBrowsingTitle)
                }

                if current.previewResource != nil, let variant = current.variants.first {
                    Text("Concept artwork · \(variant.pixelWidth) × \(variant.pixelHeight). May appear soft on higher-resolution displays.")
                        .font(.caption).foregroundStyle(.secondary)
                }
                Text(engine.status)
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            .padding(18)
        }
        }
        .contentShape(Rectangle())
        .safeAreaInset(edge: .top) {
            HStack {
                Text("Wallpaper Details").font(.headline)
                Spacer()
                Button("Done") { library.selection = nil }
                    .keyboardShortcut(.cancelAction)
            }
            .padding(12)
            .background(.regularMaterial)
        }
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
            Text(current.remoteAsset == nil ? "The imported copy moves to Trash. Your original source file is preserved." : "The protected download is deleted. You can download it again from the library.")
        }
    }

    private var canApply: Bool {
        (current.playableURL != nil || current.remoteAsset != nil) && library.downloadingID == nil
    }

    /// Applies with the current presentation and crop; downloads first if needed.
    private func apply(to targets: [DisplayProfile]) {
        guard !targets.isEmpty else { return }
        if current.playableURL != nil {
            for display in targets {
                engine.apply(current, to: display, scalingMode: scalingMode, displayManager: displays, cropPosition: crop)
            }
        } else {
            let item = current
            downloadTask = Task {
                if let downloaded = await library.downloadWallpaper(item), !Task.isCancelled {
                    for display in targets {
                        engine.apply(downloaded, to: display, scalingMode: scalingMode, displayManager: displays, cropPosition: crop)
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
            engine.applySpanned(current, displayManager: displays)
        } else {
            let item = current
            downloadTask = Task {
                if let downloaded = await library.downloadWallpaper(item), !Task.isCancelled {
                    engine.applySpanned(downloaded, displayManager: displays)
                }
                downloadTask = nil
            }
        }
    }

    private func loadDisplayCrop() {
        guard let assignment = engine.assignments[displayID], assignment.wallpaperID == current.id else {
            crop = .center; scalingMode = .fill; return
        }
        crop = assignment.cropPosition ?? .center
        scalingMode = assignment.scalingMode
    }
}


enum WallpaperDetailLayout {
    /// Taller previews when the panel has room; never more than ~40% of the panel.
    static func previewMaxHeight(panelHeight: CGFloat) -> CGFloat {
        min(340, max(110, panelHeight * 0.38))
    }
}
