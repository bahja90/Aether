import AVFoundation
import AppKit
import SwiftUI

struct LoopSeamView: View {
    let url: URL
    let range: ClosedRange<Double>
    @State private var startImage: NSImage?
    @State private var endImage: NSImage?
    @State private var failure: String?

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("Loop seam: end → start").font(.caption.bold())
            if let startImage, let endImage {
                HStack {
                    Image(nsImage: endImage).resizable().scaledToFit()
                    Image(systemName: "arrow.right")
                    Image(nsImage: startImage).resizable().scaledToFit()
                }
                .frame(maxHeight: 140)
                .accessibilityLabel("Loop end and start frames for visual comparison")
            } else if let failure { Text(failure).font(.caption).foregroundStyle(.secondary) }
            else { ProgressView("Extracting seam frames…") }
        }
        .task(id: "\(url.path)-\(range)") {
            failure = nil; startImage = nil; endImage = nil
            let generator = AVAssetImageGenerator(asset: UntrustedMedia.video(url))
            generator.appliesPreferredTrackTransform = true
            generator.requestedTimeToleranceBefore = .zero
            generator.requestedTimeToleranceAfter = .zero
            generator.maximumSize = CGSize(width: 640, height: 360)
            do {
                let start = try await generator.image(at: CMTime(seconds: range.lowerBound, preferredTimescale: 600))
                let end = try await generator.image(at: CMTime(seconds: max(range.lowerBound, range.upperBound - 1.0 / 30), preferredTimescale: 600))
                guard !Task.isCancelled else { return }
                startImage = NSImage(cgImage: start.image, size: .zero)
                endImage = NSImage(cgImage: end.image, size: .zero)
            } catch { if !Task.isCancelled { failure = "Could not extract seam frames: \(error.localizedDescription)" } }
        }
    }
}
