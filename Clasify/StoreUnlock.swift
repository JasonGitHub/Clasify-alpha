#if STORE
import ClasifyCore
import StoreKit

/// The Mac App Store version: the one non-consumable unlock, `com.cappyai.mypod.unlock`
/// (StoreKit 2). It tells the store what Apple says at the start and at each transaction update
/// (`.storeOwned`): owned unlocks, a refund locks again. "Join myPod" buys; the Restore line
/// syncs with the App Store. No price shows in the app: Apple's sheet shows it.
@MainActor
final class StoreUnlock {
    static let productID = "com.cappyai.mypod.unlock"
    private weak var store: Store?
    /// Lives as long as the app, as the one `StoreUnlock`.
    private var updates: Task<Void, Never>?

    init(store: Store) {
        self.store = store
        // A purchase made elsewhere (another Mac, Ask to Buy) or a refund comes here.
        updates = Task { [weak self] in
            for await result in Transaction.updates {
                guard case .verified(let transaction) = result, transaction.productID == Self.productID else { continue }
                await transaction.finish()
                await self?.refresh()
            }
        }
        Task { [weak self] in await self?.refresh() }
    }

    /// Sends what Apple says now.
    func refresh() async {
        let owned = await Self.owned()
        store?.send(.storeOwned(owned))
    }

    /// The unlock is in the current entitlements, verified and not revoked.
    static func owned() async -> Bool {
        for await result in Transaction.currentEntitlements {
            if case .verified(let transaction) = result, transaction.productID == productID, transaction.revocationDate == nil {
                return true
            }
        }
        return false
    }

    /// "Join myPod": Apple's purchase sheet. The end goes back as `.purchaseEnded(flow:)`.
    func buy(flow: Int) {
        Task { [weak self] in
            let result = await Self.purchase()
            self?.store?.send(.purchaseEnded(flow: flow, result))
        }
    }

    static func purchase() async -> PurchaseResult {
        guard let product = try? await Product.products(for: [productID]).first else { return .failed }
        do {
            switch try await product.purchase() {
            case .success(let verification):
                guard case .verified(let transaction) = verification else { return .failed }
                await transaction.finish()
                return .owned
            case .userCancelled: return .canceled
            case .pending: return .pending
            @unknown default: return .failed
            }
        } catch {
            return .failed
        }
    }

    /// The Restore line: `AppStore.sync()` (Apple may ask for the password), then the entitlements.
    func restore(flow: Int) {
        Task { [weak self] in
            let result: PurchaseResult
            do {
                try await AppStore.sync()
                result = await Self.owned() ? .owned : .notFound
            } catch StoreKitError.userCancelled {
                result = .canceled
            } catch {
                result = .failed
            }
            self?.store?.send(.purchaseEnded(flow: flow, result))
        }
    }
}
#endif
