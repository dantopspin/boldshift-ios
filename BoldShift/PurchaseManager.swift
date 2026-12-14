import SwiftUI
import Observation
import StoreKit

@MainActor @Observable
final class PurchaseManager {
    enum Operation: Equatable { case idle, loading, purchasing, restoring }
    private(set) var operation: Operation = .idle
    private(set) var products: [Product] = []
    private(set) var grants: [ProGrant] = []
    private(set) var checked = false
    private(set) var message: String?

    private var refreshGeneration = 0

    var hasPro: Bool { grants.contains { $0.allowsAccess(at: .now) } }

    private static func grant(_ transaction: StoreKit.Transaction, graceUntil: Date? = nil) -> ProGrant? {
        guard let product = ProProduct(rawValue: transaction.productID) else { return nil }
        switch (product, transaction.productType) {
        case (.monthly, .autoRenewable), (.lifetime, .nonConsumable): break
        default: return nil
        }
        return ProGrant(product: product, expiration: transaction.expirationDate,
                        revoked: transaction.revocationDate != nil, upgraded: transaction.isUpgraded,
                        gracePeriodExpiration: graceUntil)
    }

    /// No cached UserDefaults entitlement, and never trust a UI unlock flag.
    func verifiedGrants() async -> [ProGrant] {
        var result: [ProGrant] = []
        for await value in StoreKit.Transaction.currentEntitlements {
            guard case .verified(let transaction) = value,
                  let grant = Self.grant(transaction) else { continue }
            result.append(grant)
        }
        // Avoid a product/status lookup when a verified current grant suffices.
        if result.contains(where: { $0.allowsAccess(at: .now) }) { return result }
        guard !Task.isCancelled else { return result }
        // The nominal transaction expiration may be past while Apple is
        // granting billing grace. Trust only signed status/renewal data.
        // A failed status lookup cannot create an extra grant.
        do {
            let monthly = try await Product.products(for: [ProProduct.monthly.rawValue]).first
            if let subscription = monthly?.subscription {
                for status in try await subscription.status {
                    guard status.state == .inGracePeriod,
                          case .verified(let transaction) = status.transaction,
                          case .verified(let renewal) = status.renewalInfo,
                          transaction.productID == ProProduct.monthly.rawValue,
                          let expiration = renewal.gracePeriodExpirationDate,
                          let grant = Self.grant(transaction, graceUntil: expiration) else { continue }
                    result.append(grant)
                }
            }
        } catch {
            // A normal, verified current entitlement remains usable offline.
        }
        return result
    }

    func refresh() async {
        refreshGeneration += 1
        let generation = refreshGeneration
        let result = await verifiedGrants()
        guard !Task.isCancelled, generation == refreshGeneration else { return }
        grants = result
        checked = true
    }

    func monitor() async {
        await withTaskGroup(of: Void.self) { group in
            group.addTask { [weak self] in await self?.refresh() }
            for await update in StoreKit.Transaction.updates {
                guard !Task.isCancelled else { break }
                switch update {
                case .verified(let transaction):
                    if Self.grant(transaction) != nil { await refresh() }
                    await transaction.finish()
                case .unverified(let transaction, _):
                    // Never grants access, but finishing stops StoreKit re-delivering it on every launch.
                    await transaction.finish()
                }
            }
            group.cancelAll()
        }
    }

    func loadProducts() async {
        guard operation == .idle else { return }
        operation = .loading
        defer { operation = .idle }
        message = nil
        products = []
        do {
            let found = try await Product.products(for: ProProduct.allCases.map(\.rawValue))
            products = ProProduct.allCases.compactMap { kind in
                found.first { product in
                    guard product.id == kind.rawValue else { return false }
                    return kind == .monthly
                        ? product.type == .autoRenewable && product.subscription?.subscriptionPeriod.unit == .month && product.subscription?.subscriptionPeriod.value == 1
                        : product.type == .nonConsumable
                }
            }
            if products.isEmpty { message = String(localized: "Plans are currently unavailable. You can continue using free features.") }
        } catch {
            message = String(localized: "Plans could not be loaded. Please try again.")
        }
    }

    func buy(_ product: Product) async {
        guard operation == .idle, products.contains(where: { $0.id == product.id }) else { return }
        operation = .purchasing
        defer { operation = .idle }
        message = nil
        do {
            let current = await verifiedGrants()
            guard !Task.isCancelled else { return }
            if current.contains(where: { $0.allowsAccess(at: .now) }) { message = String(localized: "You already have active BoldShift Pro access."); return }
            switch try await product.purchase() {
            case .success(let verification):
                guard case .verified(let transaction) = verification,
                      transaction.productID == product.id,
                      Self.grant(transaction) != nil else {
                    message = String(localized: "The purchase could not be verified. No access has been granted.")
                    return
                }
                await refresh()
                await transaction.finish()
                if !hasPro { message = String(localized: "Access is not active yet. You can try restoring purchases.") }
            case .pending:
                message = String(localized: "The purchase is awaiting approval. Access will update when it is confirmed.")
            case .userCancelled: break
            @unknown default:
                message = String(localized: "The purchase did not complete.")
            }
        } catch {
            message = String(localized: "The purchase could not be completed. Please try again.")
        }
    }

    func restore() async {
        guard operation == .idle else { return }
        operation = .restoring
        defer { operation = .idle }
        message = nil
        do {
            try await AppStore.sync()
            await refresh()
            message = hasPro ? "Your access has been restored." : "No active BoldShift Pro purchase was found."
        } catch {
            message = String(localized: "Purchases could not be restored. Please try again.")
        }
    }
}

struct ProView: View {
    let purchases: PurchaseManager
    let path: Path
    @Environment(\.dismiss) private var dismiss
    @State private var managing = false

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: Metrics.large) {
                    BrandGlyph(kind: .summit, size: Metrics.posterGlyph)
                    Text("Keep climbing").typography(.display)
                    Text("Unlock all 60 steps on each of the three paths. Your existing progress, private journal and backups always remain yours.")
                        .typography(.body)
                    if !purchases.checked {
                        ProgressView("Checking access")
                    } else if purchases.hasPro {
                        Label("Pro is active", systemImage: "checkmark.circle.fill")
                    } else {
                        plans
                    }
                    Button("Manage subscriptions") { managing = true }
                        .frame(minHeight: Metrics.minTapTarget)
                        .disabled(purchases.operation != .idle)
                    Button("Restore purchases") { Task { await purchases.restore() } }
                        .disabled(purchases.operation != .idle)
                        .frame(minHeight: Metrics.minTapTarget)
                    if let message = purchases.message { Text(message).typography(.caption) }
                    Text("Monthly plans renew automatically until cancelled. Manage or cancel in your Apple account settings. Lifetime access is a one-time purchase.")
                        .typography(.caption)
                    Link("Apple Terms of Use", destination: URL(string: "https://www.apple.com/legal/internet-services/itunes/dev/stdeula/")!)
                        .frame(minHeight: Metrics.minTapTarget)
                    Text("Privacy: progress and reflections stay on this device unless you explicitly export or share them.")
                        .typography(.caption)
                }
                .padding(Metrics.pageInset)
            }
            .navigationTitle("BoldShift Pro")
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button("Close") { dismiss() } } }
            .manageSubscriptionsSheet(isPresented: $managing)
            .task {
                await purchases.refresh()
                if !purchases.hasPro { await purchases.loadProducts() }
            }
            .foregroundStyle(Palette.ink)
            .background(Palette.ground.ignoresSafeArea())
        }
    }
    private var plans: some View {
        VStack(alignment: .leading, spacing: Metrics.medium) {
            if purchases.operation == .loading { ProgressView("Loading plans") }
            ForEach(purchases.products) { product in
                VStack(alignment: .leading, spacing: Metrics.small) {
                    Text(product.displayName).typography(.cardTitle)
                    Text(product.displayPrice + (product.type == .autoRenewable ? " / month" : " one time"))
                        .typography(.title)
                    PrimaryButton(title: String(localized: "Choose ") + product.displayName, path: path) {
                        Task { await purchases.buy(product) }
                    }
                    .disabled(purchases.operation != .idle)
                }
                .padding(Metrics.cardPadding)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(Palette.card, in: RoundedRectangle(cornerRadius: Metrics.cardRadius))
            }
            if purchases.products.isEmpty && purchases.operation == .idle {
                Button("Reload plans") { Task { await purchases.loadProducts() } }
                    .frame(minHeight: Metrics.minTapTarget)
            }
        }
    }
}
