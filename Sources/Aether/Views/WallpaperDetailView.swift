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
    @State private var showingReport = false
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
                    WallpaperMediaView(wallpaper: preview, scalingMode: scalingMode)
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
                .overlay(alignment: .topLeading) {
                    WallpaperDownloadButton(wallpaper: preview, displayID: displayID, scalingMode: scalingMode, crop: crop).padding(10)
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

                LabeledContent("Author", value: current.displayAuthor)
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
                    if current.sourceURL != nil {
                        Menu {
                            if current.canEditMetadata {
                                Button("Rename…") {
                                    editedName = current.title
                                    showingRename = true
                                }
                            }
                            Divider()
                            Button("Delete Wallpaper", role: .destructive) {
                                showingDeleteConfirmation = true
                            }
                        } label: {
                            Image(systemName: "ellipsis.circle")
                        }
                        .menuStyle(.borderlessButton)
                        .accessibilityLabel("Wallpaper actions")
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

                }

                if current.canEditMetadata {
                    Picker("Category", selection: Binding(
                        get: { current.category.browsingCategory },
                        set: { library.setCategory($0, for: current) }
                    )) {
                        ForEach(WallpaperCategory.browsingCategories) { category in
                            Label(category.browsingTitle, systemImage: category.symbol).tag(category)
                        }
                    }
                }

                if !current.canEditMetadata {
                    LabeledContent("Category", value: current.category.browsingTitle)
                }

                Button {
                    guard let display = selectedDisplay else { return }
                    if current.playableURL != nil {
                        engine.apply(current, to: display, scalingMode: scalingMode, displayManager: displays, cropPosition: crop)
                    } else {
                        let item = current
                        downloadTask = Task {
                            if let downloaded = await library.downloadWallpaper(item), !Task.isCancelled {
                                engine.apply(downloaded, to: display, scalingMode: scalingMode, displayManager: displays, cropPosition: crop)
                            }
                            downloadTask = nil
                        }
                    }
                } label: {
                    Text(current.playableURL != nil ? "Apply Wallpaper" : "Download & Apply")
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(.borderedProminent)
                .controlSize(.large)
                .disabled((current.playableURL == nil && current.remoteAsset == nil) || selectedDisplay == nil || library.downloadingID != nil)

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

                if current.previewResource != nil, let variant = current.variants.first {
                    Text("Concept artwork · \(variant.pixelWidth) × \(variant.pixelHeight). May appear soft on higher-resolution displays.")
                        .font(.caption).foregroundStyle(.secondary)
                }
                Button("Report a Wallpaper Problem…") { showingReport = true }
                    .buttonStyle(.link)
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
        .onChange(of: wallpaper.id) { _, _ in loadDisplayCrop() }
        .onChange(of: displays.displays) { _, available in
            if !available.contains(where: { $0.id == displayID }) {
                displayID = available.first?.id ?? ""
            }
        }
        .sheet(isPresented: $showingReport) { WallpaperProblemReport(wallpaper: current) }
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

    private func loadDisplayCrop() {
        guard let assignment = engine.assignments[displayID], assignment.wallpaperID == current.id else {
            crop = .center; scalingMode = .fill; return
        }
        crop = assignment.cropPosition ?? .center
        scalingMode = assignment.scalingMode
    }
}


/// Reports remain on the user's Mac until they choose to send the email themselves.
private struct WallpaperProblemReport: View {
    let wallpaper: Wallpaper
    @Environment(\.dismiss) private var dismiss
    @State private var issue = "Playback / black screen"
    @State private var details = ""
    @State private var copied = false
    @State private var mailUnavailable = false
    private let reasons = ["Playback / black screen", "Download failure", "Incorrect category or tags", "Other"]
    private var report: String {
        let version = Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "Unknown"
        return """
        Aether Engine wallpaper report
        Wallpaper: \(wallpaper.title)
        ID: \(wallpaper.id.uuidString)
        Type: \(wallpaper.kind.rawValue)
        Category: \(wallpaper.category.browsingTitle)
        App version: \(version)
        Issue: \(issue)

        \(details)
        """
    }
    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text("Report a Wallpaper Problem").font(.title2.bold())
            Picker("Problem", selection: $issue) { ForEach(reasons, id: \.self) { Text($0).tag($0) } }
            Text("What happened?").font(.headline)
            TextEditor(text: $details).frame(height: 90)
                .accessibilityLabel("Describe the wallpaper problem")
            Text("Review your report. No media files, local file paths or diagnostics are attached.")
                .font(.caption).foregroundStyle(.secondary)
            ScrollView { Text(report).font(.system(.caption, design: .monospaced)).textSelection(.enabled)
                .frame(maxWidth: .infinity, alignment: .leading) }.frame(height: 160)
            if mailUnavailable { Text("No email app opened. Copy the report and send it to mohamedtag13@gmail.com.")
                .font(.caption).foregroundStyle(.secondary) }
            HStack {
                Button("Cancel", role: .cancel) { dismiss() }
                Spacer()
                Button(copied ? "Copied" : "Copy Report") {
                    NSPasteboard.general.clearContents()
                    NSPasteboard.general.setString(report, forType: .string)
                    copied = true
                }
                Button("Open Email Draft") {
                    var url = URLComponents()
                    url.scheme = "mailto"; url.path = "mohamedtag13@gmail.com"
                    url.queryItems = [URLQueryItem(name: "subject", value: "Aether wallpaper problem"),
                                      URLQueryItem(name: "body", value: report)]
                    mailUnavailable = url.url.map { !NSWorkspace.shared.open($0) } ?? true
                }
                .buttonStyle(.borderedProminent)
            }
        }.padding(24).frame(width: 540)
    }
}
