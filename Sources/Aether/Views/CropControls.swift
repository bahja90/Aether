import SwiftUI

struct CropControls: View {
    @Binding var position: CropPosition
    var body: some View {
        GroupBox("Crop Position") {
            VStack(alignment: .leading, spacing: 10) {
                Text("Move the artwork within Fill. Changes are saved for the selected display when you apply.")
                    .font(.caption).foregroundStyle(.secondary)
                Slider(value: $position.x, in: 0...1) { Text("Left to right") }
                Slider(value: $position.y, in: 0...1) { Text("Top to bottom") }
                Button("Center Artwork") { position = .center }
            }
            .padding(.top, 4)
        }
    }
}
