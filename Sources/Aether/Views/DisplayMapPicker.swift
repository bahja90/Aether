import SwiftUI

/// Picks a target display from a miniature of the real macOS arrangement.
/// Each tile shows what is currently running there; the selected tile is outlined.
struct DisplayMapPicker: View {
    @Binding var selection: String
    @EnvironmentObject private var displays: DisplayManager
    @EnvironmentObject private var engine: WallpaperEngine
    @EnvironmentObject private var library: WallpaperLibrary

    var height: CGFloat = 120

    var body: some View {
        GeometryReader { geometry in
            let tiles = DisplayArrangement.layout(displays.displays, in: geometry.size)
            ZStack(alignment: .topLeading) {
                ForEach(tiles, id: \.id) { tile in
                    if let display = displays.displays.first(where: { $0.id == tile.id }) {
                        tileView(display, rect: tile.rect)
                    }
                }
            }
        }
        .frame(height: displays.displays.isEmpty ? 0 : height)
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Display arrangement")
    }

    private func tileView(_ display: DisplayProfile, rect: CGRect) -> some View {
        let isSelected = display.id == selection
        let assigned = engine.assignments[display.id].flatMap { library.wallpaper(id: $0.wallpaperID) }
        return Button { selection = display.id } label: {
            ZStack(alignment: .bottomLeading) {
                if let assigned {
                    WallpaperMediaView(wallpaper: assigned, isPlaybackEnabled: false)
                        .opacity(0.85)
                } else {
                    Rectangle().fill(Color.secondary.opacity(0.15))
                }
                VStack(alignment: .leading, spacing: 1) {
                    HStack(spacing: 3) {
                        if display.isMain {
                            Image(systemName: "menubar.rectangle").imageScale(.small)
                        }
                        Text(display.name).lineLimit(1)
                    }
                    .font(.caption2.weight(.semibold))
                    if rect.height > 44 {
                        Text(display.classification).font(.caption2).opacity(0.8)
                    }
                }
                .foregroundStyle(assigned == nil ? Color.primary : Color.white)
                .shadow(color: assigned == nil ? .clear : .black.opacity(0.6), radius: 2)
                .padding(5)
            }
            .frame(width: rect.width, height: rect.height)
            .clipShape(RoundedRectangle(cornerRadius: 5, style: .continuous))
            .overlay {
                RoundedRectangle(cornerRadius: 5, style: .continuous)
                    .strokeBorder(isSelected ? Color.accentColor : Color.primary.opacity(0.25), lineWidth: isSelected ? 3 : 1)
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .offset(x: rect.minX, y: rect.minY)
        .help("\(display.name) · \(display.resolutionLabel)")
        .accessibilityLabel(Text(accessibilityText(display, assigned: assigned)))
        .accessibilityAddTraits(isSelected ? [.isSelected] : [])
    }

    private func accessibilityText(_ display: DisplayProfile, assigned: Wallpaper?) -> String {
        var parts = [display.name, display.resolutionLabel]
        if display.isMain { parts.append(String(localized: "Main display")) }
        if let assigned { parts.append(String(localized: "Showing \(assigned.title)")) }
        return parts.joined(separator: ", ")
    }
}
