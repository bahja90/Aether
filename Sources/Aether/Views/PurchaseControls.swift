import SwiftUI

struct PurchaseControls: View {
    @ObservedObject private var store = PurchaseStore.shared

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            if store.isWatermarkRemoved {
                Label("Thank You for Your Support", systemImage: "checkmark.seal.fill")
                    .foregroundStyle(.green)
                Text("All Aether wallpapers are watermark-free.")
                    .foregroundStyle(.secondary)
                switch store.cleanCopies {
                case .ready: EmptyView()
                case .downloading:
                    Label("Downloading your wallpapers again without the watermark…", systemImage: "arrow.down.circle")
                case .waitingForServer:
                    Label("Aether can’t reach its server. Your wallpapers keep the watermark until it can, and Aether tries again by itself.",
                          systemImage: "wifi.exclamationmark")
                case .refused:
                    Label("Aether’s server didn’t send the wallpapers without the watermark. Aether tries again in a few hours. If this stays, write to contact@aetherart.app.",
                          systemImage: "exclamationmark.triangle")
                }
            } else {
                Text("Use every Aether wallpaper for free with an Aether Engine watermark.")
                Button {
                    Task { await store.purchase() }
                } label: {
                    // Same label as the sidebar button.
                    if let product = store.product { Text("Support This Art · \(product.displayPrice)") } else { Text("Support This Art") }
                }
                .buttonStyle(RibbonButtonStyle(compact: true))
                .disabled(store.product == nil || store.isBusy)
                Text("One-time purchase. Removes the watermark from all current and future Aether wallpapers. No subscription.")
                    .font(.caption).foregroundStyle(.secondary)
            }

            Button("Restore Purchases") { Task { await store.restore() } }
                .disabled(store.isBusy)

            if store.isBusy { ProgressView().controlSize(.small) }
            if let message = store.message {
                Text(message).font(.caption).foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            if store.product == nil && !store.isBusy && !store.isWatermarkRemoved {
                Button("Retry App Store Connection") { Task { await store.loadProduct() } }
            }
            Text("When you’ve bought Support This Art, Aether sends the purchase record signed by Apple to aetherart.app, which checks it before it sends a wallpaper without the watermark. It contains no name, email address or payment details.")
                .font(.caption).foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
            Text("Your personal image and video imports are always watermark-free.")
                .font(.caption).foregroundStyle(.secondary)
        }
        .task { await store.start() }
    }
}

