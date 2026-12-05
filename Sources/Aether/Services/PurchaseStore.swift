import Foundation
import StoreKit
import Combine

/// The App Store's verified transaction history is the source of truth.
/// No preference or local "premium" flag can grant the unlock.
@MainActor
final class PurchaseStore: ObservableObject {
    static let shared = PurchaseStore()
    static let watermarkProductID = "com.bahja90.aether.removeWatermark"

    @Published private(set) var isWatermarkRemoved = false
    @Published private(set) var product: Product?
    @Published private(set) var isBusy = false
    @Published private(set) var message: String?
    private var hasStarted = false
    private var updates: Task<Void, Never>?

    init() {}

    deinit { updates?.cancel() }

    func start() async {
        guard !hasStarted else { return }
        hasStarted = true
        updates = Task { [weak self] in
            for await result in StoreKit.Transaction.updates {
                guard !Task.isCancelled else { break }
                guard case .verified(let transaction) = result,
                      transaction.productID == Self.watermarkProductID else { continue }
                await self?.refreshEntitlements()
                await transaction.finish()
            }
        }
        await refreshEntitlements()
        await loadProduct()
    }

    func refreshEntitlements() async {
        var entitled = false
        for await result in StoreKit.Transaction.currentEntitlements {
            guard case .verified(let transaction) = result,
                  transaction.productID == Self.watermarkProductID,
                  transaction.productType == .nonConsumable,
                  transaction.revocationDate == nil,
                  !transaction.isUpgraded else { continue }
            entitled = true
        }
        isWatermarkRemoved = entitled
    }

    func loadProduct() async {
        guard !isBusy else { return }
        isBusy = true
        defer { isBusy = false }
        do {
            product = try await Product.products(for: [Self.watermarkProductID])
                .first(where: { $0.id == Self.watermarkProductID && $0.type == .nonConsumable })
            if product == nil {
                message = String(localized: "Purchases are currently unavailable. You can keep using wallpapers with the watermark.")
            } else {
                message = nil
            }
        } catch {
            product = nil
            message = String(localized: "Couldn't load the App Store price. Check your connection and try again.")
        }
    }

    func purchase() async {
        guard !isBusy, let product, !isWatermarkRemoved else { return }
        isBusy = true
        message = nil
        defer { isBusy = false }
        do {
            switch try await product.purchase() {
            case .success(let result):
                guard case .verified(let transaction) = result,
                      transaction.productID == Self.watermarkProductID,
                      transaction.revocationDate == nil else {
                    message = String(localized: "The purchase could not be verified. Try Restore Purchases.")
                    return
                }
                await refreshEntitlements()
                await transaction.finish()
                message = isWatermarkRemoved ? String(localized: "Watermark removed. Thank you for supporting Aether Engine.") : String(localized: "Purchase received. Try Restore Purchases if the watermark remains.")
            case .pending:
                message = String(localized: "Purchase awaiting approval. The watermark will disappear after approval.")
            case .userCancelled:
                break
            @unknown default:
                message = String(localized: "The purchase hasn't completed. Please try again.")
            }
        } catch {
            message = String(localized: "Purchase failed: \(error.localizedDescription)")
        }
    }

    func restore() async {
        guard !isBusy else { return }
        isBusy = true
        message = nil
        defer { isBusy = false }
        do {
            // Explicit user action only; normal startup uses currentEntitlements.
            try await AppStore.sync()
            await refreshEntitlements()
            message = isWatermarkRemoved ? String(localized: "Purchase restored. Watermark removed.") : String(localized: "No watermark-removal purchase was found for this Apple Account.")
        } catch {
            message = String(localized: "Restore failed: \(error.localizedDescription)")
        }
    }
}
