import SwiftUI
import UniformTypeIdentifiers

struct WallpaperPacksView: View {
    @EnvironmentObject private var library: WallpaperLibrary
    @StateObject private var installer = WallpaperPackInstaller()
    @State private var showingManifest = false
    @State private var pack: WallpaperPack?
    @State private var error: String?
    @State private var downloadTask: Task<Void, Never>?

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                Text("Wallpaper Packs").font(.largeTitle.bold())
                Text("The bundled collection contains five original concept previews. A hosted production pack catalog has not launched yet.")
                    .foregroundStyle(.secondary)
                GroupBox("Publisher Packs · Preview") {
                    VStack(alignment: .leading, spacing: 14) {
                        Text("Open a JSON manifest from a publisher you trust. Review its author, license and file list before downloading. Metadata and checksums are publisher-provided—not proof of ownership or a verified identity.")
                            .font(.callout).foregroundStyle(.secondary)
                        Button("Open Pack Manifest…") { showingManifest = true }.disabled(installer.installing)
                        if let pack {
                            Text(pack.title).font(.title2.bold())
                            Text("By \(pack.author)")
                            Link("License: \(pack.license)", destination: pack.licenseURL)
                            ForEach(pack.assets) { asset in
                                LabeledContent(asset.title, value: "\(asset.category.browsingTitle) · \(ByteCountFormatter.string(fromByteCount: asset.byteCount, countStyle: .file))")
                            }
                            if installer.installing {
                                ProgressView()
                                Button("Cancel Download") { downloadTask?.cancel() }
                            } else {
                                Button(installer.completed ? "Installed" : "Download and Import Pack") {
                                    downloadTask = Task { await installer.install(pack, library: library) }
                                }
                                .buttonStyle(.borderedProminent)
                                .disabled(installer.completed || library.isImporting)
                            }
                        }
                        Text(installer.status).font(.caption).foregroundStyle(.secondary)
                    }.frame(maxWidth: .infinity, alignment: .leading).padding(8)
                }
            }.padding(28)
        }
        .fileImporter(isPresented: $showingManifest, allowedContentTypes: [.json]) { result in
            do {
                let url = try result.get()
                let access = url.startAccessingSecurityScopedResource()
                defer { if access { url.stopAccessingSecurityScopedResource() } }
                guard (try url.resourceValues(forKeys: [.fileSizeKey]).fileSize ?? 0) <= 262_144 else { throw PackFailure.invalidManifest }
                let manifest = try JSONDecoder().decode(WallpaperPack.self, from: Data(contentsOf: url))
                try manifest.validate()
                installer.reviewNewPack()
                pack = manifest
            } catch { self.error = error.localizedDescription }
        }
        .onDisappear { downloadTask?.cancel() }
        .alert("Pack Could Not Be Opened", isPresented: Binding(get: { error != nil }, set: { if !$0 { error = nil } })) {
            Button("OK") { error = nil }
        } message: { Text(error ?? "") }
    }
}
