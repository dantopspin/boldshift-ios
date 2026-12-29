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

    @ObservationIgnored private var refreshRequest = InteractionRequest()
    @ObservationIgnored private var refreshTask: Task<Void, Never>?

    private var forcesFreeTier: Bool {
        #if DEBUG
        return ProcessInfo.processInfo.arguments.contains("-freeTier")
        #else
        return false
        #endif
    }

    var hasPro: Bool { !forcesFreeTier && grants.contains { $0.allowsAccess(at: .now) } }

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
        guard !forcesFreeTier else { return [] }
        var result: [ProGrant] = []
        var graceCandidates = Set<UInt64>()
        for await value in StoreKit.Transaction.currentEntitlements {
            guard case .verified(let transaction) = value,
                  let grant = Self.grant(transaction) else { continue }
            result.append(grant)
            if grant.product == .monthly, !grant.revoked, !grant.upgraded,
               grant.expiration != nil, !grant.allowsAccess(at: .now) {
                graceCandidates.insert(transaction.id)
            }
        }
        // Apple includes subscriptions in grace in currentEntitlements. Only
        // check signed renewal metadata for an exact current transaction.
        // A status lookup alone cannot resurrect a refunded or absent grant.
        guard !graceCandidates.isEmpty, !Task.isCancelled else { return result }
        do {
            let monthly = try await Product.products(for: [ProProduct.monthly.rawValue]).first
            if let subscription = monthly?.subscription {
                for status in try await subscription.status {
                    guard status.state == .inGracePeriod,
                          case .verified(let transaction) = status.transaction,
                          case .verified(let renewal) = status.renewalInfo,
                          graceCandidates.contains(transaction.id),
                          transaction.productID == ProProduct.monthly.rawValue,
                          renewal.currentProductID == transaction.productID,
                          let expiration = renewal.gracePeriodExpirationDate,
                          let grant = Self.grant(transaction, graceUntil: expiration) else { continue }
                    result.append(grant)
                }
            }
        } catch {
            // No unverified extension to a subscription's expiration.
        }
        return result
    }

    /// A single process-level refresh owner. If a purchase/update/foreground
    /// request arrives during a scan, discard that scan and rerun before
    /// releasing any waiter. This prevents stale restore/purchase feedback.
    @discardableResult
    func refresh() async -> [ProGrant] {
        _ = refreshRequest.begin()
        if refreshTask == nil {
            refreshTask = Task { [weak self] in
                guard let self else { return }
                await self.runRefreshLoop()
            }
        }
        await refreshTask?.value
        return grants
    }

    private func runRefreshLoop() async {
        defer { refreshTask = nil }
        while let token = refreshRequest.current {
            let result = await verifiedGrants()
            guard refreshRequest.finish(token) else { continue }
            grants = result
            checked = true
        }
    }

    private func reconcileVerified(_ transaction: StoreKit.Transaction) async {
        guard let transactionGrant = Self.grant(transaction), !forcesFreeTier else { return }
        let current = await refresh()
        if transactionGrant.canFinish(after: current, at: .now) {
            await transaction.finish()
        }
    }

    func monitor() async {
        await withTaskGroup(of: Void.self) { group in
            group.addTask { [weak self] in _ = await self?.refresh() }
            for await update in StoreKit.Transaction.updates {
                guard !Task.isCancelled else { break }
                // Ignore unverified/unknown transactions; acknowledging them
                // would tell StoreKit a service was delivered when it wasn't.
                if case .verified(let transaction) = update {
                    await reconcileVerified(transaction)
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
            if products.isEmpty {
                message = String(localized: "Plans are currently unavailable. You can continue using free features.")
            } else if products.count < ProProduct.allCases.count {
                message = String(localized: "Some plans are unavailable right now. You can reload them.")
            }
        } catch {
            message = String(localized: "Plans could not be loaded. Please try again.")
        }
    }

    func buy(_ product: Product) async {
        guard !forcesFreeTier, operation == .idle,
              let selected = products.first(where: { $0.id == product.id }) else { return }
        operation = .purchasing
        defer { operation = .idle }
        message = nil
        do {
            let current = await refresh()
            guard !Task.isCancelled else { return }
            if current.contains(where: { $0.allowsAccess(at: .now) }) { message = String(localized: "You already have active BoldShift Pro access."); return }
            switch try await selected.purchase() {
            case .success(let verification):
                guard case .verified(let transaction) = verification,
                      transaction.productID == selected.id,
                      Self.grant(transaction) != nil else {
                    message = String(localized: "The purchase could not be verified. No access has been granted.")
                    return
                }
                await reconcileVerified(transaction)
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
        guard !forcesFreeTier, operation == .idle else { return }
        operation = .restoring
        defer { operation = .idle }
        message = nil
        do {
            try await AppStore.sync()
            let current = await refresh()
            message = current.contains(where: { $0.allowsAccess(at: .now) })
                ? String(localized: "Your access has been restored.")
                : String(localized: "No active BoldShift Pro purchase was found.")
        } catch {
            message = String(localized: "Purchases could not be restored. Please try again.")
        }
    }
}

/// Links the plans page needs. Terms is Apple's standard agreement.
enum ProLinks {
    static let terms = URL(string: "https://www.apple.com/legal/internet-services/itunes/dev/stdeula/")!
    /// The same policy on the web, which App Store Connect asks for. The app shows its own
    /// copy (`PrivacyPolicyView`) either way, and links to this once an address is set.
    static let privacy: URL? = nil
}

/// Plans, as on boards 49 and 50: Pip, what comes next on this path, Monthly and Lifetime as
/// selectable rows, one Continue button with its terms, what stays free, then the links.
/// Buying here turns the page into a thank-you that leads to the next step.
struct ProView: View {
    let model: AppModel
    let profile: Profile
    @Environment(\.dismiss) private var dismiss
    @State private var managing = false
    @State private var showingPrivacy = false
    @State private var chosenID: Product.ID?
    /// Plans were on offer here, so Pro turning on is news worth a page of its own.
    @State private var offered = false
    @State private var unlocked = false
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private var purchases: PurchaseManager { model.purchases }
    private var path: Path { profile.selectedPath }
    private var completed: Int { profile.progress(for: path).completedCount }
    private var ahead: TrailAhead { TrailAhead(completed: completed) }
    private var ordered: [Product] { purchases.products }
    private var chosen: Product? { ordered.first { $0.id == chosenID } ?? ordered.first }
    private func campName(_ number: Int) -> String { model.curriculum?.campName(path: path, number: number) ?? String(localized: "Camp \(number)") }

    var body: some View {
        Group {
            if unlocked && purchases.hasPro { thanks } else { plansPage }
        }
        .foregroundStyle(Palette.ink)
        .background((unlocked ? Palette.ground : Palette.card).ignoresSafeArea())
        .floatingSheetStyle()
        .manageSubscriptionsSheet(isPresented: $managing)
        .sheet(isPresented: $showingPrivacy) {
            NavigationStack {
                PrivacyPolicyView()
                    .toolbar { ToolbarItem(placement: .confirmationAction) { Button("Done") { showingPrivacy = false } } }
            }
        }
        .presentationDragIndicator(.visible)
        .haptic(.finish, trigger: unlocked) { _, new in new }
        .onChange(of: purchases.checked && !purchases.hasPro, initial: true) { _, offering in
            if offering { offered = true }
        }
        .onChange(of: purchases.hasPro) { _, active in
            guard active, offered else { return }
            withAnimation(Motion.change(reduceMotion)) { unlocked = true }
        }
        .task {
            await purchases.refresh()
            if !purchases.hasPro { await purchases.loadProducts() }
        }
    }

    // MARK: Plans

    private var plansPage: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: Space.section) {
                VStack(alignment: .leading, spacing: Space.beside) {
                    HStack(alignment: .top) {
                        PipView(size: PipSize.medium, mood: .celebrating)
                        Spacer()
                        CloseButton(label: "Not now") { dismiss() }
                    }
                    VStack(alignment: .leading, spacing: Space.close) {
                        Text(completed == 7 && !purchases.hasPro ? String(localized: "Camp 1 reached · 7 free steps done") : String(localized: "BoldShift Pro"))
                            .typography(.caption).textCase(.uppercase).tracking(0.5).foregroundStyle(Palette.goldText)
                        Text(heading).typography(.display).accessibilityAddTraits(.isHeader)
                        if !purchases.hasPro {
                            Text(summary).typography(.body).foregroundStyle(Palette.inkSecondary)
                        }
                    }
                    .fixedSize(horizontal: false, vertical: true)
                }
                if !purchases.checked {
                    ProgressView("Checking access").frame(maxWidth: .infinity)
                } else if purchases.hasPro {
                    VStack(alignment: .leading, spacing: Space.peer) {
                        Label("Pro is active", systemImage: "checkmark.circle.fill")
                            .typography(.label).foregroundStyle(Palette.action(for: path))
                        Button("Keep climbing") { dismiss() }
                            .buttonStyle(PrimaryFillStyle(path: path))
                        message
                    }
                } else {
                    if completed < 60 { trail }
                    VStack(alignment: .leading, spacing: Space.peer) {
                        plans
                        message
                    }
                }
                VStack(spacing: Space.close) {
                    if !purchases.hasPro { alwaysFree }
                    links
                }
            }
            .padding(.horizontal, Inset.page)
            .padding(.top, Space.section)
            .padding(.bottom, Space.section)
        }
        .scrollBounceBehavior(.basedOnSize)
    }

    private var heading: String {
        if purchases.hasPro { return String(localized: "You're on BoldShift Pro.") }
        if completed == 60 { return String(localized: "Keep exploring with BoldShift Pro") }
        guard completed >= 7 else { return String(localized: "Keep climbing with BoldShift Pro") }
        guard let next = ahead.camps.first else { return String(localized: "Next up: the summit") }
        return String(localized: "Next up: \(campName(next.number))")
    }

    private var summary: String {
        if completed == 60 {
            return String(localized: "You've reached this summit. Pro keeps the full three-path curriculum open, including unused exercises to practise privately.")
        }
        return completed >= 7
            ? String(localized: "\(60 - completed) more steps to the summit, one at a time, at your pace.")
            : String(localized: "The first 7 steps of each path are free. Pro opens the other 53.")
    }

    /// The way up from here: the next camps by name, then the rest to the summit.
    private var trail: some View {
        VStack(alignment: .leading, spacing: 0) {
            ForEach(Array(ahead.camps.enumerated()), id: \.element.id) { index, camp in
                stop(campName(camp.number), steps(camp.first, camp.last), current: index == 0 && completed >= 7) {
                    Text("\(camp.number)").typography(.cardTitle)
                }
            }
            stop(ahead.moreCamps == 0 ? String(localized: "The summit")
                 : ahead.moreCamps == 1 ? String(localized: "1 more camp, then the summit")
                 : String(localized: "\(ahead.moreCamps) more camps, then the summit"),
                 String(localized: "\(steps(ahead.restFirst, 60)), plus the other two paths"), last: true) {
                BrandIcon(kind: .climb, size: 20)
            }
        }
        .accessibilityElement(children: .contain)
    }

    private func steps(_ first: Int, _ last: Int) -> String {
        first == last ? String(localized: "Step \(first)") : String(localized: "Steps \(first)–\(last)")
    }

    private func stop<Mark: View>(_ title: String, _ detail: String, current: Bool = false, last: Bool = false,
                                  @ViewBuilder mark: () -> Mark) -> some View {
        HStack(alignment: .top, spacing: Space.beside) {
            mark()
                .foregroundStyle(current ? Palette.onAction : Palette.action(for: path))
                .minimumScaleFactor(0.5)
                .frame(width: Metrics.iconTile, height: Metrics.iconTile)
                .background(current ? Palette.action(for: path) : Palette.tint(for: path), in: Circle())
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 0) {
                Text(title).typography(.label)
                Text(detail).typography(.caption).foregroundStyle(Palette.inkSecondary)
            }
            .fixedSize(horizontal: false, vertical: true)
            .padding(.bottom, last ? 0 : Space.peer)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(alignment: .topLeading) {
            if !last {
                DashedLine()
                    .stroke(Palette.action(for: path).opacity(0.3),
                            style: StrokeStyle(lineWidth: Stroke.selected, lineCap: .round, dash: [4, 5]))
                    .frame(width: Metrics.iconTile)
                    .padding(.top, Metrics.iconTile + Space.tight)
                    .padding(.bottom, Space.tight)
            }
        }
        .accessibilityElement(children: .combine)
    }

    private struct DashedLine: Shape {
        func path(in rect: CGRect) -> SwiftUI.Path {
            SwiftUI.Path { $0.move(to: CGPoint(x: rect.midX, y: rect.minY)); $0.addLine(to: CGPoint(x: rect.midX, y: rect.maxY)) }
        }
    }

    @ViewBuilder private var message: some View {
        if let message = purchases.message {
            Text(message).typography(.caption).foregroundStyle(Palette.inkSecondary)
        }
    }

    private var alwaysFree: some View {
        HStack(spacing: Space.beside) {
            BrandIcon(kind: .lock).foregroundStyle(Palette.goldText)
            Text("Always free: the first 7 steps of each path, your journal and every rehearsal.")
                .typography(.caption).foregroundStyle(Palette.goldText)
                .fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 0)
        }
        .padding(.horizontal, Inset.button).padding(.vertical, Inset.row)
        .background(Palette.goldTint, in: RoundedRectangle(cornerRadius: Metrics.chipCardRadius))
    }

    private var links: some View {
        let layout = dynamicTypeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(spacing: Space.close))
            : AnyLayout(HStackLayout(spacing: Space.peer))
        return layout {
            Button("Restore") { Task { await purchases.restore() } }
                .disabled(purchases.operation != .idle)
                .frame(minHeight: Metrics.minTapTarget)
            Button("Manage") { managing = true }
                .disabled(purchases.operation != .idle)
                .frame(minHeight: Metrics.minTapTarget)
            Link("Terms", destination: ProLinks.terms)
                .frame(minHeight: Metrics.minTapTarget)
            Button("Privacy") { showingPrivacy = true }
                .frame(minHeight: Metrics.minTapTarget)
        }
        .typography(.label)
        .underline()
        .foregroundStyle(Palette.action(for: path))
        .frame(maxWidth: .infinity, minHeight: Metrics.minTapTarget)
    }

    // MARK: After buying

    private var thanks: some View {
        let next = model.next(for: profile)
        let ready = model.day(for: profile).map { profile.progress(for: path).availability(today: $0, entitled: true) } == .ready
        return VStack(spacing: Space.section) {
            ScrollView {
                VStack(spacing: Space.close) {
                    PipView(size: PipSize.hero, mood: .celebrating)
                    Text("The whole trail is open.").typography(.display).accessibilityAddTraits(.isHeader)
                    Text("Thank you for backing BoldShift. All 60 steps on every path are yours.")
                        .typography(.body).foregroundStyle(Palette.inkSecondary)
                }
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: .infinity)
                .padding(.top, Space.hero)
            }
            .scrollBounceBehavior(.basedOnSize)
            .defaultScrollAnchor(.center, for: .alignment)
            VStack(spacing: Space.section) {
                if let next, !dynamicTypeSize.isAccessibilitySize {
                    HStack(spacing: Space.beside) {
                        IconTile(kind: .climb, path: path)
                        VStack(alignment: .leading, spacing: Space.tight) {
                            Text("Step \(next.day) · \(next.title)").typography(.label)
                            Text(ready ? "Ready when you are" : "Opens tomorrow")
                                .typography(.caption).foregroundStyle(Palette.inkSecondary)
                        }
                        Spacer(minLength: 0)
                    }
                    .padding(Inset.card)
                    .cardSurface()
                    .accessibilityElement(children: .combine)
                }
                if let next, ready {
                    Button("Go to step \(next.day)") {
                        model.request(.step)
                        dismiss()
                    }
                    .buttonStyle(PrimaryFillStyle(path: path))
                } else {
                    Button("Back to my climb") { dismiss() }
                        .buttonStyle(PrimaryFillStyle(path: path))
                }
            }
        }
        .padding(.horizontal, Inset.page)
        .padding(.bottom, Space.beside)
    }

    // MARK: Plan rows

    /// "Pays for itself in 6 months", only when both of the store's prices are here to prove it.
    private var lifetimeDetail: String {
        if let lifetime = ordered.first(where: { $0.id == ProProduct.lifetime.rawValue }),
           let monthly = ordered.first(where: { $0.id == ProProduct.monthly.rawValue }),
           lifetime.priceFormatStyle.currencyCode == monthly.priceFormatStyle.currencyCode,
           let months = LifetimeValue.months(lifetime: lifetime.price, monthly: monthly.price) {
            return String(localized: "Pays for itself in \(months) months")
        }
        return String(localized: "One-time purchase")
    }

    private var plans: some View {
        VStack(alignment: .leading, spacing: Space.beside) {
            if purchases.operation == .loading { ProgressView("Loading plans").frame(maxWidth: .infinity) }
            ForEach(ordered) { product in
                let on = product.id == chosen?.id
                let monthly = product.type == .autoRenewable
                Button { chosenID = product.id } label: {
                    HStack(spacing: Space.beside) {
                        ZStack {
                            if on {
                                Circle().fill(Palette.fill(for: path))
                                Image(systemName: "checkmark").font(.caption2.weight(.black)).foregroundStyle(Palette.onAction)
                            } else {
                                Circle().strokeBorder(Palette.disabledMark, lineWidth: Stroke.selected)
                            }
                        }
                        .frame(width: 22, height: 22)
                        .accessibilityHidden(true)
                        VStack(alignment: .leading, spacing: Space.tight) {
                            Text(monthly ? "Monthly" : "Lifetime").typography(.label)
                            Text(monthly ? String(localized: "Cancel anytime") : lifetimeDetail)
                                .typography(.caption).foregroundStyle(Palette.inkSecondary)
                        }
                        Spacer(minLength: 0)
                        Text(product.displayPrice).typography(.cardTitle)
                    }
                    .padding(.horizontal, Inset.button).padding(.vertical, Inset.row)
                    .foregroundStyle(Palette.ink)
                    .choiceSurface(on, path: path)
                }
                .buttonStyle(PressableButtonStyle())
                .accessibilityAddTraits(on ? .isSelected : [])
                .accessibilityIdentifier("pro.plan.\(product.id)")
                .disabled(purchases.operation != .idle)
            }
            if purchases.products.count < ProProduct.allCases.count && purchases.operation == .idle {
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
                .padding(.top, Space.close)
                Text(monthly ? "\(chosen.displayPrice) a month, renews automatically until cancelled. Cancel anytime in your Apple account settings."
                     : "\(chosen.displayPrice) once. No subscription, nothing to cancel.")
                    .typography(.caption).foregroundStyle(Palette.inkSecondary)
                    .multilineTextAlignment(.center)
                    .frame(maxWidth: .infinity)
            }
        }
    }
}
