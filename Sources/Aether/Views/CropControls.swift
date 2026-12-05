import SwiftUI

struct CropControls: View {
    @Binding var position: CropPosition
    var body: some View {
        GroupBox("Crop Position") {
            VStack(alignment: .leading, spacing: 10) {
                Text("Move the artwork within Fill. Changes are saved for the selected display when you apply.")
                    .font(.caption).foregroundStyle(.secondary)
                SliderRow("Left to right") { AetherSlider("Left to right", value: $position.x, in: 0...1) }
                SliderRow("Top to bottom") { AetherSlider("Top to bottom", value: $position.y, in: 0...1) }
                Button("Center Artwork") { position = .center }
            }
            .padding(.top, 4)
        }
    }
}

/// A label and a slider, with the label in a fixed-width column so the sliders of a group start
/// and end at the same place.
struct SliderRow<Content: View>: View {
    let title: LocalizedStringKey
    var labelWidth: CGFloat = 96
    let content: Content

    init(_ title: LocalizedStringKey, labelWidth: CGFloat = 96, @ViewBuilder content: () -> Content) {
        self.title = title
        self.labelWidth = labelWidth
        self.content = content()
    }

    var body: some View {
        HStack(spacing: 10) {
            Text(title)
                .lineLimit(2)
                .minimumScaleFactor(0.85)
                .frame(width: labelWidth, alignment: .leading)
            content.frame(maxWidth: .infinity)
        }
        .accessibilityElement(children: .contain)
    }
}
