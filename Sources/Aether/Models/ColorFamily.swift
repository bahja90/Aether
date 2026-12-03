import Foundation
import SwiftUI

/// Colour search: each wallpaper's three palette colours sorted into simple families.
enum ColorFamily: String, CaseIterable, Identifiable, Sendable {
    case red, orange, yellow, green, teal, blue, purple, pink, dark, light
    var id: Self { self }

    var title: String {
        switch self {
        case .red: String(localized: "Red")
        case .orange: String(localized: "Orange")
        case .yellow: String(localized: "Yellow")
        case .green: String(localized: "Green")
        case .teal: String(localized: "Teal")
        case .blue: String(localized: "Blue")
        case .purple: String(localized: "Purple")
        case .pink: String(localized: "Pink")
        case .dark: String(localized: "Dark")
        case .light: String(localized: "Light")
        }
    }

    var swatch: Color {
        switch self {
        case .red: Color(red: 0.9, green: 0.22, blue: 0.2)
        case .orange: Color(red: 0.98, green: 0.55, blue: 0.16)
        case .yellow: Color(red: 0.97, green: 0.83, blue: 0.2)
        case .green: Color(red: 0.25, green: 0.72, blue: 0.35)
        case .teal: Color(red: 0.16, green: 0.7, blue: 0.72)
        case .blue: Color(red: 0.2, green: 0.45, blue: 0.95)
        case .purple: Color(red: 0.56, green: 0.33, blue: 0.92)
        case .pink: Color(red: 0.93, green: 0.36, blue: 0.68)
        case .dark: Color(red: 0.1, green: 0.1, blue: 0.13)
        case .light: Color(red: 0.95, green: 0.95, blue: 0.93)
        }
    }

    /// The family of one hex colour ("261E46"), or nil for a neutral grey.
    static func family(hex: String) -> ColorFamily? {
        let clean = hex.trimmingCharacters(in: CharacterSet.alphanumerics.inverted)
        guard clean.count == 6, let value = UInt32(clean, radix: 16) else { return nil }
        let r = Double((value >> 16) & 0xFF) / 255, g = Double((value >> 8) & 0xFF) / 255, b = Double(value & 0xFF) / 255
        let maxC = max(r, g, b), minC = min(r, g, b), delta = maxC - minC
        if maxC < 0.2 { return .dark }
        let saturation = maxC == 0 ? 0 : delta / maxC
        if saturation < 0.15 { return maxC > 0.82 ? .light : nil }
        var hue: Double
        if maxC == r { hue = 60 * ((g - b) / delta).truncatingRemainder(dividingBy: 6) }
        else if maxC == g { hue = 60 * ((b - r) / delta + 2) }
        else { hue = 60 * ((r - g) / delta + 4) }
        if hue < 0 { hue += 360 }
        switch hue {
        case ..<15: return .red
        case ..<40: return .orange
        case ..<65: return .yellow
        case ..<160: return .green
        case ..<195: return .teal
        case ..<255: return .blue
        case ..<290: return .purple
        case ..<345: return .pink
        default: return .red
        }
    }

    static func families(of palette: WallpaperPalette) -> Set<ColorFamily> {
        Set([palette.primary, palette.secondary, palette.accent].compactMap(family(hex:)))
    }

    /// A search word that names a colour ("blue", "Blau", "أزرق").
    static func matching(_ query: String) -> ColorFamily? {
        let word = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !word.isEmpty else { return nil }
        return allCases.first {
            $0.rawValue.caseInsensitiveCompare(word) == .orderedSame
                || $0.title.compare(word, options: [.caseInsensitive, .diacriticInsensitive]) == .orderedSame
        }
    }
}
