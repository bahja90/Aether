import Foundation
import CoreGraphics

struct CropPosition: Codable, Hashable {
    var x: Double = 0.5
    var y: Double = 0.5
    static let center = CropPosition()
    var horizontal: Double { x.isFinite ? min(max(x, 0), 1) : 0.5 }
    var vertical: Double { y.isFinite ? min(max(y, 0), 1) : 0.5 }
}

enum CropLayout {
    /// Top-left coordinates; native layers convert the result to bottom-left.
    static func frame(source: CGSize, container: CGSize, mode: WallpaperScalingMode, position: CropPosition) -> CGRect {
        guard source.width > 0, source.height > 0, container.width > 0, container.height > 0 else { return .zero }
        let x = container.width / source.width, y = container.height / source.height
        let scale = mode == .fill ? max(x, y) : min(x, y)
        let size = CGSize(width: source.width * scale, height: source.height * scale)
        let anchor = mode == .fill ? position : .center
        return CGRect(x: (container.width - size.width) * CGFloat(anchor.horizontal),
                      y: (container.height - size.height) * CGFloat(anchor.vertical),
                      width: size.width, height: size.height)
    }
}
