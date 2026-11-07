import SwiftUI

struct WallpaperDetailView: View {
    let wallpaper: Wallpaper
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
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                ZStack(alignment: .topTrailing) {
                    WallpaperMediaView(wallpaper: preview, playbackRate: current.playbackRate, scalingMode: scalingMode)
                        .aspectRatio(selectedDisplay?.aspectRatio ?? (16.0 / 9.0), contentMode: .fit)
                        .frame(maxHeight: 320)
                        .frame(maxWidth: .infinity)
                        .background(.black)
                        .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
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

                VStack(alignment: .leading, spacing: 5) {
                    Text(current.title).font(.title2.bold())
                        .lineLimit(2).truncationMode(.middle).help(current.title)
                    Text(current.collection.contains(current.resolution)
                         ? current.collection
                         : "\(current.collection) · \(current.resolution)")
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }

                HStack {
                    Button { library.toggleFavorite(current) } label: {
                        Label(current.isFavorite ? "Favorited" : "Favorite", systemImage: current.isFavorite ? "heart.fill" : "heart")
                    }
                    .buttonStyle(.bordered)
                    Spacer()
                    Label(current.kind.rawValue, systemImage: current.kind == .animated ? "play.fill" : "photo")
                        .foregroundStyle(.secondary)
                    if current.sourceURL != nil {
                        Menu {
                            Button("Rename…") {
                                editedName = current.title
                                showingRename = true
                            }
                            Divider()
                            Button("Delete Wallpaper", role: .destructive) {
                                showingDeleteConfirmation = true
                            }
                        } label: {
                            Image(systemName: "ellipsis.circle")
                        }
                        .menuStyle(.borderlessButton)
                    }
                }

                Divider()

                GroupBox("Display") {
                    VStack(alignment: .leading, spacing: 12) {
                        Text("Apply to").font(.caption).foregroundStyle(.secondary)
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
                    SceneLayerEditor(wallpaper: current)
                    GroupBox("Single-Effect Preset · Beta") {
                        VStack(alignment: .leading, spacing: 6) {
                        Text("Choosing a preset replaces custom scene layers.").font(.caption).foregroundStyle(.secondary)
                        Picker("Atmosphere", selection: Binding(
                            get: { current.sceneEffect ?? .none },
                            set: { effect in
                                library.setSceneEffect(effect, for: current)
                                refreshAppliedScene()
                            }
                        )) {
                            ForEach(SceneEffect.allCases) { effect in
                                Text(effect.rawValue).tag(effect)
                            }
                        }
                        .padding(.top, 4)
                        }
                    }
                }

                if current.kind == .animated || current.usesScene {
                    GroupBox("Motion") {
                        VStack(alignment: .leading, spacing: 10) {
                            HStack {
                                Label("Playback speed", systemImage: "speedometer")
                                Spacer()
                                Text(String(format: "%.2f×", current.playbackRate)).monospacedDigit()
                            }
                            Slider(value: Binding(
                                get: { Double(current.playbackRate) },
                                set: { value in
                                    let rate = Float(value)
                                    library.setPlaybackRate(rate, for: current)
                                    engine.setRate(rate, for: current.id)
                                }
                            ), in: 0.25...2, step: 0.05)
                            HStack {
                                Text("0.25×")
                                Spacer()
                                Button("Reset to 1×") {
                                    library.setPlaybackRate(1, for: current)
                                    engine.setRate(1, for: current.id)
                                }
                                Spacer()
                                Text("2×")
                            }
                            .font(.caption)
                            .foregroundStyle(.secondary)
                        }
                        .padding(.top, 4)
                    }
                }

                if current.sourceURL != nil {
                    Picker("Category", selection: Binding(
                        get: { current.category.browsingCategory },
                        set: { library.setCategory($0, for: current) }
                    )) {
                        ForEach(WallpaperCategory.browsingCategories) { category in
                            Label(category.browsingTitle, systemImage: category.symbol).tag(category)
                        }
                    }
                }

                Button {
                    guard let display = selectedDisplay else { return }
                    engine.apply(current, to: display, scalingMode: scalingMode, displayManager: displays, cropPosition: crop)
                } label: {
                    Text("Apply Wallpaper")
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(.borderedProminent)
                .controlSize(.large)
                .disabled(current.playableURL == nil || selectedDisplay == nil)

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
            Text("The imported file moves to Trash. The bundled catalog and your original source file are unchanged.")
        }
    }

    private func refreshAppliedScene() {
        for assignment in Array(engine.assignments.values) where assignment.wallpaperID == current.id {
            guard let display = displays.displays.first(where: { $0.id == assignment.displayID }) else { continue }
            engine.apply(current, to: display, scalingMode: assignment.scalingMode, displayManager: displays)
        }
    }

    private func loadDisplayCrop() {
        guard let assignment = engine.assignments[displayID], assignment.wallpaperID == current.id else {
            crop = .center; return
        }
        crop = assignment.cropPosition ?? .center
        scalingMode = assignment.scalingMode
    }
}
