import SwiftUI

/// Space bar on a card: the wallpaper large, over a dark backdrop. Arrow keys move to the
/// neighbouring wallpaper, Space or Esc closes, Return applies to the main display.
struct QuickLookView: View {
    let wallpaper: Wallpaper
    @EnvironmentObject private var library: WallpaperLibrary
    @EnvironmentObject private var engine: WallpaperEngine
    @EnvironmentObject private var displays: DisplayManager
    @FocusState private var focused: Bool
    @State private var downloading = false

    private var current: Wallpaper { library.wallpaper(id: wallpaper.id) ?? wallpaper }

    private var neighbours: [Wallpaper] {
        library.filtered.filter { $0.playableURL != nil || $0.remoteAsset != nil }
    }

    private var aspect: CGFloat {
        guard let variant = current.variants.first, variant.pixelHeight > 0 else { return 16 / 9 }
        return CGFloat(variant.pixelWidth) / CGFloat(variant.pixelHeight)
    }

    private var mainDisplay: DisplayProfile? { displays.displays.first(where: \.isMain) ?? displays.displays.first }

    var body: some View {
        ZStack {
            Color.black.opacity(0.9)
                .ignoresSafeArea()
                .contentShape(Rectangle())
                .onTapGesture { close() }
            VStack(spacing: 16) {
                WallpaperMediaView(wallpaper: current, scalingMode: .fit,
                                   living: engine.livingScene, depthAllowed: engine.isDepthEnabled(for: current.id))
                    .aspectRatio(aspect, contentMode: .fit)
                    .background(.black)
                    .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
                    .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).strokeBorder(.white.opacity(0.15)))
                    .shadow(color: (current.colors.last ?? AetherTheme.violet).opacity(0.45), radius: 40)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                HStack(spacing: 12) {
                    VStack(alignment: .leading, spacing: 3) {
                        Text(current.title).font(.title2.bold()).lineLimit(1)
                        Text("\(current.creditedAuthor ?? String(localized: "Your import")) · \(current.resolution)")
                            .foregroundStyle(.white.opacity(0.7)).lineLimit(1)
                    }
                    Spacer(minLength: 12)
                    Button { step(-1) } label: { Image(systemName: "chevron.left") }
                        .buttonStyle(GlassIconButtonStyle())
                        .help("Previous (←)")
                        .accessibilityLabel("Previous wallpaper")
                    Button { step(1) } label: { Image(systemName: "chevron.right") }
                        .buttonStyle(GlassIconButtonStyle())
                        .help("Next (→)")
                        .accessibilityLabel("Next wallpaper")
                    Button { library.toggleFavorite(current) } label: {
                        Image(systemName: current.isFavorite ? "heart.fill" : "heart")
                            .foregroundStyle(current.isFavorite ? AetherTheme.orchid : .white)
                    }
                    .buttonStyle(GlassIconButtonStyle())
                    .accessibilityLabel(Text(LocalizedStringKey(current.isFavorite ? "Remove Favorite" : "Add Favorite")))
                    Button { apply() } label: {
                        Text(downloading ? String(localized: "Downloading…")
                             : (current.playableURL == nil ? String(localized: "Download & Apply") : String(localized: "Apply")))
                    }
                    .buttonStyle(RibbonButtonStyle(compact: true))
                    .disabled(downloading || mainDisplay == nil)
                    .help(mainDisplay.map { "Show on \($0.name) (Return)" } ?? "")
                    Button("Details") { library.select(current); close() }
                        .buttonStyle(.bordered)
                    Button { close() } label: { Image(systemName: "xmark") }
                        .buttonStyle(GlassIconButtonStyle())
                        .keyboardShortcut(.cancelAction)
                        .help("Close (Space or Esc)")
                        .accessibilityLabel("Close Quick Look")
                }
                .foregroundStyle(.white)
            }
            .padding(36)
        }
        .environment(\.colorScheme, .dark)
        .focusable()
        .focusEffectDisabled()
        .focused($focused)
        .onAppear { focused = true }
        .onKeyPress(.space) { close(); return .handled }
        .onKeyPress(.leftArrow) { step(-1); return .handled }
        .onKeyPress(.rightArrow) { step(1); return .handled }
        .onKeyPress(.return) { apply(); return .handled }
        .accessibilityAddTraits(.isModal)
    }

    private func close() { library.quickLook = nil }

    private func step(_ offset: Int) {
        let list = neighbours
        guard !list.isEmpty else { return }
        let index = list.firstIndex { $0.id == current.id } ?? 0
        let next = list[(index + offset + list.count) % list.count]
        library.previewedWallpaper = next
        library.quickLook = next
    }

    private func apply() {
        guard let display = mainDisplay, !downloading else { return }
        ReviewPrompt.noteApply()
        if current.playableURL != nil {
            engine.apply(current, to: display, scalingMode: engine.assignments[display.id]?.scalingMode ?? .fill, displayManager: displays, byUser: true)
            return
        }
        let item = current
        downloading = true
        Task {
            if let downloaded = await library.downloadWallpaper(item) {
                engine.apply(downloaded, to: display, scalingMode: .fill, displayManager: displays, byUser: true)
            }
            downloading = false
        }
    }
}
