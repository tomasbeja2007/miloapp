import Foundation
import Observation
import StoreKit

/// StoreKit 2 entitlement gate: Onboarding → Paywall → App. Re-shows the paywall if the entitlement lapses.
@Observable
final class EntitlementManager {
    static let shared = EntitlementManager()

    private(set) var isPro = false
    private(set) var hasLoaded = false
    private(set) var products: [Product] = []
    private(set) var activeProductID: String?
    private(set) var expirationDate: Date?
    private(set) var isInTrial = false
    var purchaseInFlight = false
    var errorMessage: String?

    @ObservationIgnored private var updatesTask: Task<Void, Never>?

    /// DEBUG-only bypass: launch argument `-MiloSkipPaywall` or the hidden toggle in the Debug menu.
    var debugBypass: Bool {
        #if DEBUG
        return ProcessInfo.processInfo.arguments.contains("-MiloSkipPaywall") || AppSettings.shared.debugBypassPaywall
        #else
        return false
        #endif
    }

    var hasAccess: Bool { isPro || debugBypass }

    func start() {
        guard updatesTask == nil else { return }
        updatesTask = Task { [weak self] in
            for await result in Transaction.updates {
                if case .verified(let transaction) = result {
                    await transaction.finish()
                }
                await self?.refresh()
            }
        }
        Task {
            await loadProducts()
            await refresh()
        }
    }

    func loadProducts() async {
        do {
            let loaded = try await Product.products(for: Brand.ProductID.all)
            products = loaded.sorted { $0.price > $1.price }
        } catch {
            errorMessage = String(localized: "Couldn't reach the App Store. Check your connection and try again.")
        }
    }

    func product(_ id: String) -> Product? { products.first { $0.id == id } }

    func refresh() async {
        var active = false
        var productID: String?
        var expires: Date?
        var trial = false
        for await result in Transaction.currentEntitlements {
            guard case .verified(let t) = result, t.revocationDate == nil else { continue }
            guard Brand.ProductID.all.contains(t.productID) else { continue }
            if let exp = t.expirationDate, exp < Date() { continue }
            active = true
            productID = t.productID
            expires = t.expirationDate
            trial = t.offer?.type == .introductory && t.offer?.paymentMode == .freeTrial
        }
        isPro = active
        activeProductID = productID
        expirationDate = expires
        isInTrial = trial
        hasLoaded = true
    }

    /// Returns true when the purchase unlocked Pro.
    @discardableResult
    func purchase(_ product: Product) async -> Bool {
        purchaseInFlight = true
        defer { purchaseInFlight = false }
        do {
            let result = try await product.purchase()
            switch result {
            case .success(let verification):
                guard case .verified(let transaction) = verification else {
                    errorMessage = String(localized: "The purchase couldn't be verified.")
                    return false
                }
                await transaction.finish()
                await refresh()
                if transaction.offer?.paymentMode == .freeTrial {
                    NotificationService.shared.scheduleTrialEnding(trialStart: transaction.purchaseDate)
                }
                return isPro
            case .userCancelled, .pending:
                return false
            @unknown default:
                return false
            }
        } catch {
            errorMessage = String(localized: "Something went wrong with the App Store. Please try again.")
            return false
        }
    }

    func restore() async {
        do { try await AppStore.sync() } catch { errorMessage = String(localized: "Nothing to restore yet.") }
        await refresh()
    }

    /// "€29.99/year", from the product itself.
    static func priceLine(_ product: Product) -> String {
        guard let period = product.subscription?.subscriptionPeriod else { return product.displayPrice }
        switch period.unit {
        case .year: return String(localized: "\(product.displayPrice)/year")
        case .month: return String(localized: "\(product.displayPrice)/month")
        case .week: return String(localized: "\(product.displayPrice)/week")
        case .day: return String(localized: "\(product.displayPrice)/day")
        @unknown default: return product.displayPrice
        }
    }

    /// ≈ monthly equivalent for annual plans (secondary text only).
    static func monthlyEquivalent(_ product: Product) -> String? {
        guard product.subscription?.subscriptionPeriod.unit == .year else { return nil }
        let monthly = product.price / 12
        return monthly.formatted(product.priceFormatStyle)
    }
}
