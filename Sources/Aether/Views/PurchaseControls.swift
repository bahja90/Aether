import SwiftUI

struct PurchaseControls: View {
    @ObservedObject private var store = PurchaseStore.shared

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            if store.isWatermarkRemoved {
                Label("Thank You for Your Support", systemImage: "checkmark.seal.fill")
                    .foregroundStyle(.green)
                Text("All catalog wallpapers are watermark-free.")
                    .foregroundStyle(.secondary)
            } else {
                Text("Use every catalog wallpaper for free with an Aether Engine watermark.")
                Button {
                    Task { await store.purchase() }
                } label: {
                    Text(store.product.map { "Support This Art — \($0.displayPrice)" } ?? "Support This Art")
                }
                .buttonStyle(RibbonButtonStyle(compact: true))
                .disabled(store.product == nil || store.isBusy)
                Text("One-time purchase. Removes the watermark from all current and future catalog wallpapers. No subscription.")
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
            Text("Your personal image and video imports are always watermark-free.")
                .font(.caption).foregroundStyle(.secondary)
        }
        .task { await store.start() }
    }
}

