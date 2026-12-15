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

    var hasPro: Bool {
        #if DEBUG
        // UI tests launch with -freeTier so a leftover test purchase can't hide the free states.
        if ProcessInfo.processInfo.arguments.contains("-freeTier") { return false }
        #endif
        return grants.contains { $0.allowsAccess(at: .now) }
    }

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

/// Plans, as in mockup 7: Pip, what Pro adds, Monthly and Lifetime as selectable rows,
/// one Continue button, the renewal terms, then Restore, Manage and Terms.
struct ProView: View {
    let purchases: PurchaseManager
    let path: Path
    /// Steps done on the current path, for the "Camp 1 reached" line.
    var completed = 0
    @Environment(\.dismiss) private var dismiss
    @State private var managing = false
    @State private var chosenID: Product.ID?

    private var ordered: [Product] {
        purchases.products.sorted { a, b in
            if a.type == b.type { return a.id < b.id }
            return a.type == .autoRenewable && b.type != .autoRenewable
        }
    }
    private var chosen: Product? { ordered.first { $0.id == chosenID } ?? ordered.first }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                HStack(alignment: .top) {
                    PipView(size: 76, mood: purchases.hasPro ? .celebrating : .happy)
                    Spacer()
                    Button { dismiss() } label: {
                        Image(systemName: "xmark").font(.footnote.weight(.heavy)).foregroundStyle(Palette.inkSecondary)
                            .frame(width: 38, height: 38)
                            .background(Palette.cardMuted, in: Circle())
                    }
                    .accessibilityLabel("Not now")
                    .frame(minWidth: Metrics.minTapTarget, minHeight: Metrics.minTapTarget)
                }
                VStack(alignment: .leading, spacing: 6) {
                    Text(completed == 7 && !purchases.hasPro ? String(localized: "Camp 1 reached · 7 free steps done") : String(localized: "BoldShift Pro"))
                        .typography(.caption).textCase(.uppercase).tracking(0.5).foregroundStyle(Palette.goldText)
                    // Once bought, the sheet confirms instead of selling.
                    Text(purchases.hasPro ? "You're on BoldShift Pro." : "Keep climbing with BoldShift Pro")
                        .typography(.display).accessibilityAddTraits(.isHeader)
                }
                VStack(alignment: .leading, spacing: 10) {
                    feature(.climb, "All 60 steps on every path")
                    feature(.tent, "Every camp, through to the summit")
                    feature(.lock, "Your progress stays yours, always")
                }
                if !purchases.checked {
                    ProgressView("Checking access").frame(maxWidth: .infinity)
                } else if purchases.hasPro {
                    Label("Pro is active", systemImage: "checkmark.circle.fill")
                        .typography(.label).foregroundStyle(Palette.action(for: path))
                    Button("Keep climbing") { dismiss() }
                        .buttonStyle(PrimaryFillStyle(path: path))
                } else {
                    plans
                }
                if let message = purchases.message {
                    Text(message).typography(.caption).foregroundStyle(Palette.inkSecondary)
                }
                HStack(spacing: 18) {
                    Button("Restore") { Task { await purchases.restore() } }
                        .disabled(purchases.operation != .idle)
                    Button("Manage") { managing = true }
                        .disabled(purchases.operation != .idle)
                    Link("Terms", destination: URL(string: "https://www.apple.com/legal/internet-services/itunes/dev/stdeula/")!)
                }
                .typography(.label)
                .underline()
                .foregroundStyle(Palette.action(for: path))
                .frame(maxWidth: .infinity, minHeight: Metrics.minTapTarget)
            }
            .padding(.horizontal, 22)
            .padding(.top, Metrics.medium)
            .padding(.bottom, Metrics.large)
        }
        .scrollBounceBehavior(.basedOnSize)
        .foregroundStyle(Palette.ink)
        .background(Palette.card.ignoresSafeArea())
        .floatingSheetStyle()
        .manageSubscriptionsSheet(isPresented: $managing)
        .presentationDragIndicator(.visible)
        .task {
            await purchases.refresh()
            if !purchases.hasPro { await purchases.loadProducts() }
        }
    }

    private func feature(_ kind: BrandIcon.Kind, _ text: LocalizedStringKey) -> some View {
        HStack(spacing: Metrics.medium) {
            IconTile(kind: kind, path: path)
            Text(text).typography(.label)
        }
    }

    private var plans: some View {
        VStack(alignment: .leading, spacing: 10) {
            if purchases.operation == .loading { ProgressView("Loading plans").frame(maxWidth: .infinity) }
            ForEach(ordered) { product in
                let on = product.id == chosen?.id
                let monthly = product.type == .autoRenewable
                Button { chosenID = product.id } label: {
                    HStack(spacing: Metrics.medium) {
                        ZStack {
                            if on {
                                Circle().fill(Palette.fill(for: path))
                                Image(systemName: "checkmark").font(.caption2.weight(.black)).foregroundStyle(Palette.onAction)
                            } else {
                                Circle().strokeBorder(Palette.disabledMark, lineWidth: 2)
                            }
                        }
                        .frame(width: 22, height: 22)
                        .accessibilityHidden(true)
                        VStack(alignment: .leading, spacing: 1) {
                            HStack(spacing: 6) {
                                Text(monthly ? "Monthly" : "Lifetime").typography(.label)
                                if !monthly {
                                    Text("Best value").typography(.caption).foregroundStyle(Palette.goldText)
                                        .padding(.horizontal, 7).padding(.vertical, 2)
                                        .background(Palette.goldTint, in: RoundedRectangle(cornerRadius: Metrics.labelRadius))
                                }
                            }
                            Text(monthly ? "Cancel anytime" : "Pay once, keep it for good")
                                .typography(.caption).foregroundStyle(Palette.inkSecondary)
                        }
                        Spacer(minLength: 0)
                        Text(product.displayPrice).typography(.cardTitle)
                    }
                    .padding(.horizontal, Metrics.medium + 4).padding(.vertical, 14)
                    .foregroundStyle(Palette.ink)
                    .background(on ? Palette.tint(for: path) : Palette.card, in: RoundedRectangle(cornerRadius: Metrics.optionCardRadius))
                    .overlay(RoundedRectangle(cornerRadius: Metrics.optionCardRadius)
                        .strokeBorder(on ? Palette.fill(for: path) : Palette.hairline, lineWidth: on ? 2.5 : 1.5))
                }
                .buttonStyle(PressableButtonStyle())
                .accessibilityAddTraits(on ? .isSelected : [])
            }
            if purchases.products.isEmpty && purchases.operation == .idle {
                Button("Reload plans") { Task { await purchases.loadProducts() } }
                    .buttonStyle(SecondaryFillStyle())
            }
            if let chosen {
                let monthly = chosen.type == .autoRenewable
                Button(monthly ? "Continue with Monthly" : "Continue with Lifetime") {
                    Task { await purchases.buy(chosen) }
                }
                .buttonStyle(PrimaryFillStyle(path: path))
                .disabled(purchases.operation != .idle)
                .padding(.top, Metrics.small)
                Text(monthly ? "\(chosen.displayPrice) a month, renews automatically until cancelled. Cancel anytime in your Apple account settings. Your earned steps and journal stay free."
                     : "\(chosen.displayPrice) once. No subscription. Your earned steps and journal stay free.")
                    .typography(.caption).foregroundStyle(Palette.inkSecondary)
                    .multilineTextAlignment(.center)
                    .frame(maxWidth: .infinity)
            }
        }
    }
}
