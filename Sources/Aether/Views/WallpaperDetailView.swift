import SwiftUI

struct WallpaperDetailView: View {
    let wallpaper: Wallpaper
    @EnvironmentObject private var library: WallpaperLibrary
    @EnvironmentObject private var engine: WallpaperEngine
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        VStack(spacing: 0) {
            ZStack(alignment: .topTrailing) {
                WallpaperMediaView(wallpaper: wallpaper, playbackRate: engine.playbackRate)
                    .frame(height: 380)
                Button { dismiss() } label: {
                    Image(systemName: "xmark").padding(8).background(.ultraThinMaterial, in: Circle())
                }.buttonStyle(.plain).padding(18)
                if wallpaper.kind == .animated && wallpaper.sourceURL == nil {
                    Image(systemName: "play.circle.fill")
                        .font(.system(size: 64)).foregroundStyle(.white.opacity(0.9))
                }
            }

            VStack(alignment: .leading, spacing: 22) {
                HStack {
                    VStack(alignment: .leading, spacing: 4) {
                        Text(wallpaper.title).font(.title.bold())
                        Text("\(wallpaper.collection)  ·  \(wallpaper.resolution)")
                            .foregroundStyle(.secondary)
                    }
                    Spacer()
                    Button { library.toggleFavorite(wallpaper) } label: {
                        Image(systemName: wallpaper.isFavorite ? "heart.fill" : "heart")
                    }.buttonStyle(.bordered)
                    Button(wallpaper.sourceURL == nil ? "Preview Only" : "Apply Wallpaper") {
                        engine.apply(wallpaper)
                    }
                        .buttonStyle(.borderedProminent).controlSize(.large)
                        .disabled(wallpaper.sourceURL == nil)
                }

                if wallpaper.kind == .animated {
                    VStack(alignment: .leading, spacing: 10) {
                        HStack {
                            Label("Playback Speed", systemImage: "speedometer")
                            Spacer()
                            Text(String(format: "%.2f×", engine.playbackRate)).monospacedDigit()
                        }.font(.headline)
                        HStack {
                            Text("0.25×").font(.caption).foregroundStyle(.secondary)
                            Slider(value: Binding(
                                get: { Double(engine.playbackRate) },
                                set: { engine.setRate(Float($0)) }
                            ), in: 0.25...2, step: 0.05)
                            Text("2×").font(.caption).foregroundStyle(.secondary)
                        }
                        HStack(spacing: 8) {
                            ForEach([0.5, 0.75, 1.0, 1.5, 2.0], id: \.self) { rate in
                                Button("\(rate, specifier: "%g")×") { engine.setRate(Float(rate)) }
                                    .buttonStyle(.bordered)
                            }
                        }
                    }
                    .padding(16).background(.quaternary.opacity(0.5), in: RoundedRectangle(cornerRadius: 14))
                }

                Text(engine.status).font(.caption).foregroundStyle(.secondary)
            }
            .padding(26)
        }
        .frame(width: 760)
    }
}
