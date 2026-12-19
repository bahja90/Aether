import SwiftUI

/// Picks wallpapers by their pictures, not their names: a grid of small previews, each with a
/// check circle, plus a filter, a name search and Select All. Used when creating a playlist and
/// when adding wallpapers to one. No system list, so no blue selection highlight.
struct WallpaperPickerGrid: View {
    let wallpapers: [Wallpaper]
    @Binding var selection: Set<UUID>
    /// Hidden when only one wallpaper may be chosen (screen savers).
    var allowsSelectAll = true
    @State private var query = ""
    @State private var kind: KindFilter = .all

    enum KindFilter: String, CaseIterable, Hashable {
        case all = "All", pictures = "Pictures", videos = "Videos"
    }

    private var shown: [Wallpaper] {
        let trimmed = query.trimmingCharacters(in: .whitespacesAndNewlines)
        return wallpapers.filter { wallpaper in
            switch kind {
            case .all: break
            case .pictures: guard wallpaper.kind != .animated else { return false }
            case .videos: guard wallpaper.kind == .animated else { return false }
            }
            return trimmed.isEmpty || wallpaper.title.localizedCaseInsensitiveContains(trimmed)
        }
    }

    private var allShownSelected: Bool {
        !shown.isEmpty && shown.allSatisfy { selection.contains($0.id) }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 10) {
                AetherSegmented("Show", selection: $kind, options: KindFilter.allCases) {
                    LocalizedStringKey($0.rawValue)
                }
                .fixedSize()
                HStack(spacing: 6) {
                    Image(systemName: "magnifyingglass").foregroundStyle(.secondary)
                    TextField("Search by name", text: $query).textFieldStyle(.plain)
                }
                .padding(.horizontal, 10)
                .frame(height: 30)
                .background(Capsule().fill(Color.primary.opacity(0.06)))
                .overlay(Capsule().strokeBorder(Color.primary.opacity(0.1)))
                .frame(maxWidth: 220)
                Spacer(minLength: 8)
                if allowsSelectAll {
                Button {
                    if allShownSelected { selection.subtract(shown.map(\.id)) } else { selection.formUnion(shown.map(\.id)) }
                } label: {
                    if allShownSelected { Text("Clear Selection") } else { Text("Select All") }
                }
                .buttonStyle(SoftButtonStyle())
                .disabled(shown.isEmpty)
                }
            }
            ScrollView {
                if shown.isEmpty {
                    Text("No wallpapers match.")
                        .foregroundStyle(.secondary)
                        .frame(maxWidth: .infinity, minHeight: 120)
                } else {
                    LazyVGrid(columns: [GridItem(.adaptive(minimum: 136), spacing: 12)], spacing: 14) {
                        ForEach(shown) { wallpaper in
                            PickerTile(wallpaper: wallpaper, isSelected: selection.contains(wallpaper.id)) {
                                if selection.contains(wallpaper.id) { selection.remove(wallpaper.id) } else { selection.insert(wallpaper.id) }
                            }
                        }
                    }
                    .padding(4)
                }
            }
            .background(Color.primary.opacity(0.035), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
        }
    }
}

/// One wallpaper in a picker: its picture, a check circle and its name.
private struct PickerTile: View {
    let wallpaper: Wallpaper
    let isSelected: Bool
    let toggle: () -> Void

    var body: some View {
        Button(action: toggle) {
            VStack(alignment: .leading, spacing: 6) {
                WallpaperThumbnailTile(wallpaper: wallpaper, highlighted: isSelected)
                    .overlay(alignment: .topLeading) { SelectionCheck(isOn: isSelected).padding(7) }
                Text(wallpaper.title)
                    .font(.caption.weight(isSelected ? .semibold : .regular))
                    .lineLimit(1)
                    .truncationMode(.middle)
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .focusEffectDisabled()
        .help(wallpaper.title)
        // Replacing the button's children with one element also drops its press action, so VoiceOver
        // (and anything else that presses through accessibility) could not pick a screen saver or a
        // playlist wallpaper (0.65.3). Give the element the button's action back.
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(wallpaper.title)
        .accessibilityAddTraits(isSelected ? [.isButton, .isSelected] : .isButton)
        .accessibilityAction(.default, toggle)
    }
}

/// A wallpaper's small picture with Aether's outline: the ribbon gradient when highlighted.
/// Always a plain still or video poster (never the Metal effects preview), so grids stay light.
struct WallpaperThumbnailTile: View {
    let wallpaper: Wallpaper
    var highlighted = false

    var body: some View {
        WallpaperMediaView(wallpaper: wallpaper, isPlaybackEnabled: false, stillThumbnail: true)
            .aspectRatio(16 / 10, contentMode: .fit)
            .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
            .overlay {
                RoundedRectangle(cornerRadius: 10, style: .continuous)
                    .strokeBorder(highlighted ? AnyShapeStyle(AetherTheme.ribbon) : AnyShapeStyle(Color.primary.opacity(0.1)),
                                  lineWidth: highlighted ? 2.5 : 1)
            }
            .overlay(alignment: .bottomTrailing) {
                if wallpaper.kind == .animated {
                    Image(systemName: "play.fill")
                        .font(.system(size: 8, weight: .bold))
                        .foregroundStyle(.white)
                        .padding(5)
                        .background(Circle().fill(AetherTheme.night.opacity(0.7)))
                        .padding(6)
                        .accessibilityHidden(true)
                }
            }
    }
}

/// A round check: violet with a white tick when on, an outlined circle when off.
struct SelectionCheck: View {
    let isOn: Bool

    var body: some View {
        ZStack {
            Circle().fill(isOn ? AnyShapeStyle(AetherTheme.violet) : AnyShapeStyle(AetherTheme.night.opacity(0.35)))
            Circle().strokeBorder(.white.opacity(isOn ? 0 : 0.9), lineWidth: 1.5)
            if isOn {
                Image(systemName: "checkmark").font(.system(size: 10, weight: .bold)).foregroundStyle(.white)
            }
        }
        .frame(width: 22, height: 22)
        .shadow(color: .black.opacity(0.3), radius: 2, y: 1)
        .accessibilityHidden(true)
    }
}
