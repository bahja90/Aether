import AppKit
import SwiftUI

struct StorageManagerView: View {
    @EnvironmentObject private var library: WallpaperLibrary
    @EnvironmentObject private var engine: WallpaperEngine
    @Environment(\.dismiss) private var dismiss
    @State private var selected: Set<UUID> = []
    @State private var confirmingTrash = false
    @State private var deletionError: String?
    @State private var duplicateGroups: [[Wallpaper]]?
    @State private var findingDuplicates = false
    private var items: [Wallpaper] { library.wallpapers.filter { $0.sourceURL != nil }.sorted { bytes($0) > bytes($1) } }
    private var selectedItems: [Wallpaper] { items.filter { selected.contains($0.id) } }

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack {
                Text("Manage Storage").font(.title2.bold())
                Spacer()
                Button("Done") { dismiss() }.keyboardShortcut(.cancelAction)
            }
            Text("Largest files first. Use ⌘-click or Shift-click to select multiple wallpapers.")
                .font(.callout).foregroundStyle(.secondary)
            HStack(spacing: 18) {
                summary(String(localized: "My imports"), items.filter { $0.remoteAsset == nil })
                summary(String(localized: "Aether wallpapers"), items.filter { $0.remoteAsset != nil })
                Spacer()
                Text("\(selectedItems.count) selected · \(size(selectedItems.reduce(0) { $0 + bytes($1) }))")
                    .font(.caption).foregroundStyle(.secondary)
            }
            List(selection: $selected) {
                ForEach(items) { wallpaper in
                    HStack(spacing: 12) {
                        WallpaperMediaView(wallpaper: wallpaper, isPlaybackEnabled: false)
                            .frame(width: 76, height: 48).clipShape(RoundedRectangle(cornerRadius: 6))
                        VStack(alignment: .leading, spacing: 4) {
                            Text(wallpaper.title).lineLimit(1).truncationMode(.middle)
                            Text("\(wallpaper.kind == .animated ? String(localized: "Animated") : String(localized: "Static")) · \(wallpaper.resolution)")
                                .font(.caption).foregroundStyle(.secondary)
                            if engine.assignments.values.contains(where: { $0.wallpaperID == wallpaper.id }) {
                                Label("Applied", systemImage: "display").font(.caption)
                            }
                        }
                        Spacer()
                        Text(size(bytes(wallpaper))).monospacedDigit().font(.callout)
                    }
                    .tag(wallpaper.id)
                    .contextMenu {
                        if !wallpaper.requiresWatermark {
                            Button("Show in Finder") {
                                if let url = wallpaper.sourceURL { NSWorkspace.shared.activateFileViewerSelecting([url]) }
                            }
                        }
                    }
                }
            }
            .overlay {
                if items.isEmpty { ContentUnavailableView("No Imported Wallpapers", systemImage: "internaldrive") }
            }
            HStack {
                Button(LocalizedStringKey(selected.count == items.count ? "Deselect All" : "Select All")) {
                    selected = selected.count == items.count ? [] : Set(items.map(\.id))
                }.disabled(items.isEmpty)
                Button(LocalizedStringKey(findingDuplicates ? "Checking…" : "Select Duplicates")) { findDuplicates() }
                    .disabled(findingDuplicates || items.isEmpty)
                    .help("Finds imports that are exactly the same file and selects the extra copies (the oldest copy stays).")
                Button("Select Unused Downloads") {
                    let lastUsed = Dictionary(engine.history.map { ($0.assignment.wallpaperID, $0.date) }, uniquingKeysWith: { max($0, $1) })
                    let unused = library.unusedCatalogDownloads(applied: Set(engine.assignments.values.map(\.wallpaperID)),
                                                                lastUsed: lastUsed, olderThanDays: 30)
                    selected = Set(unused.map(\.id))
                }
                .help("Aether wallpapers that aren’t showing, aren’t favorites and haven’t been used for 30 days. They can be downloaded again.")
                Spacer()
                Button("Move to Trash…", role: .destructive) { confirmingTrash = true }
                    .disabled(selectedItems.isEmpty)
            }
        }
        .padding(22).panelFrame(width: 720, height: 460)
        .confirmationDialog("Move \(selectedItems.count) wallpapers to Trash?", isPresented: $confirmingTrash) {
            Button("Move to Trash", role: .destructive) { trashSelected() }
        } message: {
            Text("Wallpapers in this selection that are showing will stop. Your own imports move to the Trash; the original files are kept. Downloaded Aether wallpapers are removed and can be downloaded again.")
        }
        .alert(LocalizedStringKey(duplicateGroups?.isEmpty == true ? "No Duplicates" : "Duplicates Found"), isPresented: Binding(
            get: { duplicateGroups != nil }, set: { if !$0 { duplicateGroups = nil } }
        )) {
            Button("OK") { duplicateGroups = nil }
        } message: {
            let extra = (duplicateGroups ?? []).reduce(0) { $0 + $1.count - 1 }
            Text(extra == 0 ? String(localized: "Every imported file in your library is different.")
                 : String(localized: "\(extra) extra copies are selected. Check them, then choose Move to Trash."))
        }
        .alert("Some Files Could Not Be Removed", isPresented: Binding(
            get: { deletionError != nil }, set: { if !$0 { deletionError = nil } }
        )) { Button("OK") { deletionError = nil } } message: { Text(deletionError ?? "") }
    }

    private func summary(_ title: String, _ group: [Wallpaper]) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(title).font(.caption).foregroundStyle(.secondary)
            Text("\(group.count) · \(size(group.reduce(0) { $0 + bytes($1) }))").font(.headline.monospacedDigit())
        }
    }

    private func bytes(_ item: Wallpaper) -> Int64 {
        guard let url = item.sourceURL else { return 0 }
        return Int64((try? url.resourceValues(forKeys: [.fileSizeKey]).fileSize) ?? 0)
    }
    private func size(_ bytes: Int64) -> String { ByteCountFormatter.string(fromByteCount: bytes, countStyle: .file) }
    private func findDuplicates() {
        findingDuplicates = true
        let snapshot = library.wallpapers
        Task {
            let groups = await Task.detached(priority: .userInitiated) { DuplicateFinder.groups(in: snapshot) }.value
            selected = Set(groups.flatMap { $0.dropFirst().map(\.id) })
            duplicateGroups = groups
            findingDuplicates = false
        }
    }

    private func trashSelected() {
        var errors: [String] = []
        for item in selectedItems {
            do {
                try library.delete(item)
                engine.removeAssignments(for: item.id)
                selected.remove(item.id)
            } catch { errors.append("\(item.title): \(error.localizedDescription)") }
        }
        if !errors.isEmpty { deletionError = errors.joined(separator: "\n") }
    }
}

