import Foundation
import StoreKit
import Combine

/// The App Store's verified transaction history is the source of truth.
/// No preference or local "premium" flag can grant the unlock, and neither can a purchase made in
/// Xcode's StoreKit test environment, which macOS signs on the person's own Mac (0.65.6).
@MainActor
final class PurchaseStore: ObservableObject {
    static let shared = PurchaseStore()
    nonisolated static let watermarkProductID = "com.bahja90.aether.removeWatermark"

    @Published private(set) var isWatermarkRemoved = false
    @Published private(set) var product: Product?
    @Published private(set) var isBusy = false
    @Published private(set) var message: String?
    /// The purchase as Apple signed it, while it grants the unlock. Aether's server checks it before
    /// it hands out a wallpaper without the watermark (0.66). Kept in memory only.
    private(set) var signedPurchase: String?
    /// False until Apple's records were read once, so "not a supporter" is never assumed at launch.
    private(set) var hasReadEntitlements = false
    /// How far the wallpapers without the watermark are, for the purchase controls.
    @Published var cleanCopies = CleanCopies.ready
    enum CleanCopies { case ready, downloading, waitingForServer, refused }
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

    /// Read at launch, on every StoreKit update and every few hours while Aether runs, so a
    /// refund or a change of Apple Account takes effect without a restart.
    func refreshEntitlements() async {
        var signed: String?
        for await result in StoreKit.Transaction.currentEntitlements {
            guard case .verified(let transaction) = result, Self.grantsUnlock(transaction) else { continue }
            signed = result.jwsRepresentation
        }
        let entitled = signed != nil
        signedPurchase = signed
        hasReadEntitlements = true
        if isWatermarkRemoved != entitled { isWatermarkRemoved = entitled }
    }

    private static func grantsUnlock(_ transaction: StoreKit.Transaction) -> Bool {
        grantsUnlock(productID: transaction.productID,
                     isNonConsumable: transaction.productType == .nonConsumable,
                     isRevoked: transaction.revocationDate != nil, isUpgraded: transaction.isUpgraded,
                     appBundleID: transaction.appBundleID, runningBundleID: Bundle.main.bundleIdentifier,
                     environment: transaction.environment)
    }

    /// The rules for a transaction Apple's signature already vouches for. Sandbox purchases stay
    /// valid: App Review and TestFlight make those.
    nonisolated static func grantsUnlock(productID: String, isNonConsumable: Bool, isRevoked: Bool, isUpgraded: Bool,
                                         appBundleID: String, runningBundleID: String?,
                                         environment: AppStore.Environment) -> Bool {
        productID == watermarkProductID && isNonConsumable && !isRevoked && !isUpgraded
            && appBundleID == runningBundleID && environment != .xcode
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
                guard case .verified(let transaction) = result, Self.grantsUnlock(transaction) else {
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
