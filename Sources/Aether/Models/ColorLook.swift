import Foundation

/// The colours of one wallpaper, set by the person using it (0.67): brightness, contrast,
/// saturation, warmth and hue. Every value runs from -1 to 1 and 0 leaves the picture as it is.
///
/// All five together are one colour matrix. The scene shader, the video filter and the picture
/// filter use the same matrix, so a wallpaper looks the same in each of them. The file itself is
/// never changed. The ranges are bounded, so light and dark parts of a picture always stay
/// apart, and Aether's watermark is drawn over the finished colours, never changed by them.
struct ColorLook: Codable, Hashable, Sendable {
    var brightness: Double = 0
    var contrast: Double = 0
    var saturation: Double = 0
    var warmth: Double = 0
    var hue: Double = 0

    init(brightness: Double = 0, contrast: Double = 0, saturation: Double = 0, warmth: Double = 0, hue: Double = 0) {
        self.brightness = Self.safe(brightness)
        self.contrast = Self.safe(contrast)
        self.saturation = Self.safe(saturation)
        self.warmth = Self.safe(warmth)
        self.hue = Self.safe(hue)
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        func value(_ key: CodingKeys) -> Double { (try? c.decode(Double.self, forKey: key)) ?? 0 }
        self.init(brightness: value(.brightness), contrast: value(.contrast), saturation: value(.saturation),
                  warmth: value(.warmth), hue: value(.hue))
    }

    /// Inside the range, in steps of a hundredth, so equal looks compare as equal.
    static func safe(_ value: Double) -> Double {
        value.isFinite ? (min(max(value, -1), 1) * 100).rounded() / 100 : 0
    }

    /// The same values, inside their ranges.
    var normalized: ColorLook {
        ColorLook(brightness: brightness, contrast: contrast, saturation: saturation, warmth: warmth, hue: hue)
    }

    var isNeutral: Bool { normalized == ColorLook() }

    /// Part of the file name of the macOS desktop picture, so a new look makes a new copy.
    var fileTag: String {
        let look = normalized
        return "-l" + [look.brightness, look.contrast, look.saturation, look.warmth, look.hue]
            .map { String(Int(($0 * 100).rounded())) }.joined(separator: "_")
    }

    // MARK: The colour matrix

    /// Rows for red, green and blue. x, y and z weigh the picture's red, green and blue (0…1, as
    /// stored in the file); w is added.
    var matrix: [SIMD4<Float>] {
        let look = normalized
        let gain = 1 + look.brightness * 0.4
        let slope = 1 + look.contrast * 0.5
        let warm = [1 + look.warmth * 0.18, 1 + look.warmth * 0.02, 1 - look.warmth * 0.22]
        let colour = Self.multiply(Self.saturationMatrix(look.saturation), Self.hueMatrix(look.hue))
        // Hue and saturation first, then warmth and brightness, then contrast around middle grey.
        return (0..<3).map { row in
            let scale = warm[row] * gain * slope
            return SIMD4(Float(colour[row][0] * scale), Float(colour[row][1] * scale),
                         Float(colour[row][2] * scale), Float(0.5 - 0.5 * slope))
        }
    }

    static let neutralMatrix: [SIMD4<Float>] = [SIMD4(1, 0, 0, 0), SIMD4(0, 1, 0, 0), SIMD4(0, 0, 1, 0)]

    /// The colour this look makes of `color` (0…1).
    func apply(to color: SIMD3<Float>) -> SIMD3<Float> {
        let rows = matrix
        func channel(_ row: SIMD4<Float>) -> Float {
            min(max(row.x * color.x + row.y * color.y + row.z * color.z + row.w, 0), 1)
        }
        return SIMD3(channel(rows[0]), channel(rows[1]), channel(rows[2]))
    }

    private static func saturationMatrix(_ value: Double) -> [[Double]] {
        let amount = value < 0 ? 1 + value : 1 + value * 0.8
        let luma = [0.2126, 0.7152, 0.0722]
        return (0..<3).map { row in
            (0..<3).map { column in luma[column] * (1 - amount) + (row == column ? amount : 0) }
        }
    }

    /// Turns the colour wheel by half a circle at most, keeping greys grey.
    private static func hueMatrix(_ value: Double) -> [[Double]] {
        let c: Double = cos(value * .pi), s: Double = sin(value * .pi)
        // Each step is small on purpose: the compiler checks one long formula very slowly.
        let luma: [Double] = [0.213, 0.715, 0.072]
        let cosine: [[Double]] = [[0.787, -0.715, -0.072], [-0.213, 0.285, -0.072], [-0.213, -0.715, 0.928]]
        let sine: [[Double]] = [[-0.213, -0.715, 0.928], [0.143, 0.140, -0.283], [-0.787, 0.715, 0.072]]
        return (0..<3).map { row in
            (0..<3).map { column in
                let turned: Double = c * cosine[row][column] + s * sine[row][column]
                return luma[column] + turned
            }
        }
    }

    private static func multiply(_ a: [[Double]], _ b: [[Double]]) -> [[Double]] {
        (0..<3).map { row in
            (0..<3).map { column in (0..<3).reduce(0) { $0 + a[row][$1] * b[$1][column] } }
        }
    }

    // MARK: One-click looks

    struct Preset: Identifiable, Sendable {
        let name: String
        let look: ColorLook
        var id: String { name }
    }

    /// The names are keys in Localizable.strings.
    static let presets: [Preset] = [
        Preset(name: "Original", look: ColorLook()),
        Preset(name: "Vivid", look: ColorLook(brightness: 0.05, contrast: 0.2, saturation: 0.5)),
        Preset(name: "Soft", look: ColorLook(brightness: 0.1, contrast: -0.35, saturation: -0.25)),
        Preset(name: "Golden", look: ColorLook(brightness: 0.05, contrast: 0.1, saturation: 0.1, warmth: 0.8)),
        Preset(name: "Frost", look: ColorLook(brightness: 0.05, saturation: -0.1, warmth: -0.8)),
        Preset(name: "Evening", look: ColorLook(brightness: -0.55, contrast: -0.05, saturation: -0.1, warmth: 0.45)),
        Preset(name: "Midnight", look: ColorLook(brightness: -0.7, contrast: 0.1, saturation: -0.3, warmth: -0.6)),
        Preset(name: "Black & White", look: ColorLook(contrast: 0.1, saturation: -1)),
        Preset(name: "Noir", look: ColorLook(brightness: -0.25, contrast: 0.7, saturation: -1)),
        Preset(name: "Dream", look: ColorLook(brightness: 0.1, contrast: -0.1, saturation: 0.2, hue: 0.12)),
        Preset(name: "Other World", look: ColorLook(contrast: 0.1, saturation: 0.2, hue: 0.55))
    ]
}
