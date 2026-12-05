import SwiftUI

struct WallpaperHistoryView: View {
    @EnvironmentObject private var engine: WallpaperEngine
    @EnvironmentObject private var library: WallpaperLibrary
    @EnvironmentObject private var displays: DisplayManager
    @State private var confirmingClear = false

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            HStack(alignment: .firstTextBaseline) {
                Text("Restore a previous wallpaper, including its display, speed and crop. Up to 50 changes stay on this Mac.")
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
                Spacer(minLength: 12)
                Button("Clear…") { confirmingClear = true }
                    .buttonStyle(SoftButtonStyle())
                    .disabled(engine.history.isEmpty)
            }
            if engine.history.isEmpty {
                ContentUnavailableView("No Previous Wallpapers", systemImage: "clock.arrow.circlepath",
                    description: Text("History begins when you replace a wallpaper on a display."))
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                // Glass rows like the rest of the app, instead of a plain grey list.
                ScrollView {
                LazyVStack(spacing: 8) {
                ForEach(engine.history) { entry in
                    let wallpaper = library.wallpaper(id: entry.assignment.wallpaperID)
                    let display = displays.displays.first { $0.id == entry.assignment.displayID }
                    HStack(spacing: 14) {
                        if let wallpaper {
                            WallpaperMediaView(wallpaper: wallpaper, isPlaybackEnabled: false)
                                .frame(width: 72, height: 46).clipShape(RoundedRectangle(cornerRadius: 6))
                        }
                        VStack(alignment: .leading, spacing: 4) {
                            Text(wallpaper?.title ?? "Wallpaper no longer in library")
                                .lineLimit(1).truncationMode(.middle)
                            Text(display?.name ?? "Display disconnected").font(.caption).foregroundStyle(.secondary)
                            Text(entry.date, style: .relative).font(.caption).foregroundStyle(.secondary)
                        }
                        Spacer()
                        Button("Restore") { engine.restore(entry, library: library, displayManager: displays) }
                            .buttonStyle(SoftButtonStyle())
                            .disabled(wallpaper?.playableURL == nil || display == nil)
                    }
                    .padding(.horizontal, 12).padding(.vertical, 8)
                    .glassPanel(radius: 14)
                }
                }
                }
            }
        }
        .padding(24)
        .confirmationDialog("Clear wallpaper history?", isPresented: $confirmingClear) {
            Button("Clear History", role: .destructive) { engine.clearHistory() }
        } message: { Text("Wallpapers and active display assignments are preserved.") }
    }
}
