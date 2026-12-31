import SwiftUI
import Observation
import StoreKit

@MainActor @Observable
final class PurchaseManager {
    enum Operation: Equatable { case idle, loading, purchasing, restoring }
    private(set) var operation: Operation = .idle
    /// What the plans page sells.
    private(set) var products: [Product] = []
    var lifetime: Product? { product(.lifetime) }
    /// The welcome price, only when it's really lower than Lifetime.
    private(set) var welcome: Product?
    /// The subscription Apple will still renew, for someone who also owns Lifetime.
    private(set) var renewing: ProProduct?
    /// A purchase is waiting for someone else's approval.
    private(set) var awaitingApproval = false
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
    /// Paid once: there's nothing more to sell them.
    var ownsLifetime: Bool { !forcesFreeTier && Self.hasLifetime(grants) }

    private static func hasLifetime(_ grants: [ProGrant]) -> Bool {
        grants.contains { !$0.product.isSubscription && $0.allowsAccess(at: .now) }
    }
    func product(_ kind: ProProduct) -> Product? { products.first { $0.id == kind.rawValue } }

    private static func grant(_ transaction: StoreKit.Transaction, graceUntil: Date? = nil) -> ProGrant? {
        guard let product = ProProduct(rawValue: transaction.productID),
              transaction.productType == (product.isSubscription ? .autoRenewable : .nonConsumable) else { return nil }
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
            if grant.product.isSubscription, !grant.revoked, !grant.upgraded,
               grant.expiration != nil, !grant.allowsAccess(at: .now) {
                graceCandidates.insert(transaction.id)
            }
        }
        // Apple includes subscriptions in grace in currentEntitlements. Only
        // check signed renewal metadata for an exact current transaction.
        // A status lookup alone cannot resurrect a refunded or absent grant.
        guard !graceCandidates.isEmpty, !Task.isCancelled else { return result }
        do {
            for status in try await Self.subscriptionStatuses() {
                guard status.state == .inGracePeriod,
                      case .verified(let transaction) = status.transaction,
                      case .verified(let renewal) = status.renewalInfo,
                      graceCandidates.contains(transaction.id),
                      renewal.currentProductID == transaction.productID,
                      let expiration = renewal.gracePeriodExpirationDate,
                      let grant = Self.grant(transaction, graceUntil: expiration), grant.product.isSubscription else { continue }
                result.append(grant)
            }
        } catch {
            // No unverified extension to a subscription's expiration.
        }
        return result
    }

    /// Monthly and Weekly share one group, so either product knows the status of both.
    private static func subscriptionStatuses() async throws -> [Product.SubscriptionInfo.Status] {
        let ids = ProProduct.allCases.filter(\.isSubscription).map(\.rawValue)
        return try await Product.products(for: ids).first?.subscription?.status ?? []
    }

    /// Lifetime doesn't stop a subscription, and only Apple's page can. Says which one is still on.
    func checkRenewal() async {
        guard ownsLifetime else { renewing = nil; return }
        guard let statuses = try? await Self.subscriptionStatuses(), !Task.isCancelled else { return }
        renewing = statuses.lazy.compactMap { status -> ProProduct? in
            guard [.subscribed, .inGracePeriod, .inBillingRetryPeriod].contains(status.state),
                  case .verified(let renewal) = status.renewalInfo, renewal.willAutoRenew else { return nil }
            return ProProduct(rawValue: renewal.autoRenewPreference ?? renewal.currentProductID)
        }.first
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
        welcome = nil
        #if DEBUG
        // Lets a test see the page without prices, whatever store the simulator remembers.
        if ProcessInfo.processInfo.arguments.contains("-noPrices") { return }
        #endif
        do {
            let found = try await Product.products(for: ProProduct.allCases.map(\.rawValue))
            products = ProProduct.plans.compactMap { kind in
                found.first { product in
                    guard product.id == kind.rawValue else { return false }
                    guard kind.isSubscription else { return product.type == .nonConsumable }
                    guard product.type == .autoRenewable, let period = product.subscription?.subscriptionPeriod else { return false }
                    // The App Store may call a week seven days.
                    return kind == .monthly ? period.unit == .month && period.value == 1
                        : (period.unit == .week && period.value == 1) || (period.unit == .day && period.value == 7)
                }
            }
            if let lifetime {
                welcome = found.first { $0.id == ProProduct.welcome.rawValue && $0.type == .nonConsumable && $0.price < lifetime.price }
            }
            // With no plans at all, the page says so itself.
            if !hasPro, !products.isEmpty, products.count < ProProduct.plans.count {
                message = String(localized: "Some plans are unavailable right now. You can reload them.")
            }
        } catch {
            products = []
        }
    }

    func buy(_ product: Product) async {
        guard !forcesFreeTier, operation == .idle,
              let selected = (products + [welcome].compactMap { $0 }).first(where: { $0.id == product.id }) else { return }
        operation = .purchasing
        defer { operation = .idle }
        message = nil
        do {
            let current = await refresh()
            guard !Task.isCancelled else { return }
            // A subscriber may still buy Lifetime. Nobody pays for the same thing twice.
            if Self.hasLifetime(current) || (selected.type != .nonConsumable && hasPro) { message = String(localized: "You already have active BoldShift Pro access."); return }
            switch try await selected.purchase() {
            case .success(let verification):
                guard case .verified(let transaction) = verification,
                      transaction.productID == selected.id,
                      Self.grant(transaction) != nil else {
                    message = String(localized: "The purchase could not be verified. No access has been granted.")
                    return
                }
                awaitingApproval = false
                await reconcileVerified(transaction)
                await checkRenewal()
                if !hasPro { message = String(localized: "Access is not active yet. You can try restoring purchases.") }
            case .pending:
                awaitingApproval = true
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

/// Plans, as on boards 283-289: the climb, what Pro opens, Monthly and Weekly side by side with
/// Lifetime as a line below, then one button with its terms and the links.
/// Buying here turns the page into a thank-you that leads to the next step.
struct ProView: View {
    let model: AppModel
    let profile: Profile
    /// Opened from a page that isn't saved yet: the thank-you leads back to it, not on to a step.
    var backTitle: LocalizedStringKey? = nil
    /// What they just tapped: the first words are about that (boards 182–184).
    var reason = PlansReason.climb
    /// Bought at the welcome price: straight to the thank-you.
    var bought = false
    @Environment(\.dismiss) private var dismiss
    @State private var managing = false
    @State private var showingPrivacy = false
    @State private var chosenID: Product.ID?
    /// The first request has come back, so an empty list means the prices didn't load.
    @State private var asked = false
    /// Measured so the picture gives way before the plans do: both prices are in view without scrolling.
    @State private var pageHeight: CGFloat = 0
    @State private var wordsHeight: CGFloat = 0
    @State private var footerHeight: CGFloat = 0
    /// Plans were on offer here, so Pro turning on is news worth a page of its own.
    @State private var offered = false
    @State private var unlocked = false
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private var purchases: PurchaseManager { model.purchases }
    private var thanking: Bool { (unlocked || bought) && purchases.hasPro }
    private var path: Path { profile.selectedPath }
    private var completed: Int { profile.progress(for: path).completedCount }
    private var progress: PathProgress { profile.progress(for: path) }
    private var facts: PlansFacts { PlansFacts(progress: progress) }
    /// Monthly is chosen until they pick. Never Weekly by itself, unless it's all there is.
    private var chosen: Product? {
        purchases.products.first { $0.id == chosenID } ?? purchases.product(.monthly) ?? purchases.lifetime ?? purchases.products.first
    }
    private func campName(_ number: Int) -> String { model.curriculum?.campName(path: path, number: number) ?? String(localized: "Camp \(number)") }

    var body: some View {
        Group {
            if thanking { thanks } else { plansPage }
        }
        .foregroundStyle(Palette.ink)
        .background((thanking ? Palette.ground : Palette.card).ignoresSafeArea())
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
            await purchases.checkRenewal()
            if !purchases.ownsLifetime { await purchases.loadProducts() }
            asked = true
        }
        .onChange(of: managing) { _, open in
            if !open { Task { await purchases.checkRenewal() } }
        }
    }

    // MARK: Plans

    private var selling: Bool { purchases.checked && !purchases.hasPro }
    /// The button stays in view while the page scrolls; at accessibility sizes it scrolls with the rest.
    private var pinsFooter: Bool { selling && !dynamicTypeSize.isAccessibilitySize }

    /// A 4.7-inch iPhone. What the picture already says steps aside there, so both prices stay in view.
    private var isShort: Bool { pinsFooter && pageHeight > 0 && pageHeight < 700 }

    /// Boards 126-128: the climb itself, what Pro opens, the plans, one button.
    private var plansPage: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: Space.close) {
                PlansTrail(path: path, completed: completed, height: pictureHeight)
                    .overlay(alignment: .topTrailing) {
                        CloseButton(label: "Not now") { dismiss() }.padding(.top, Space.section).padding(.trailing, Inset.button)
                    }
                VStack(alignment: .leading, spacing: isShort ? Space.close : Inset.button) {
                    VStack(alignment: .leading, spacing: Space.tight) {
                        if !isShort {
                            eyebrow
                                .typography(.caption).textCase(.uppercase).tracking(0.5).foregroundStyle(Palette.goldText)
                        }
                        Text(heading).typography(.display)
                            // Two lines, a little smaller on a narrow phone; at accessibility sizes it wraps freely.
                            .lineLimit(dynamicTypeSize.isAccessibilitySize ? nil : 2)
                            .minimumScaleFactor(dynamicTypeSize.isAccessibilitySize ? 1 : 0.75)
                            .accessibilityAddTraits(.isHeader)
                    }
                    .fixedSize(horizontal: false, vertical: true)
                    if !purchases.checked {
                        ProgressView("Checking access").frame(maxWidth: .infinity)
                    } else if purchases.hasPro {
                        Label("Pro is active", systemImage: "checkmark.circle.fill")
                            .typography(.label).foregroundStyle(Palette.accent(for: path))
                        if purchases.renewing != nil { stillRenews }
                        Button("Keep climbing") { dismiss() }
                            .buttonStyle(PrimaryFillStyle(path: path))
                        if let renewing = purchases.renewing {
                            turnOff(renewing).buttonStyle(SecondaryFillStyle())
                        } else if !purchases.ownsLifetime, let lifetime = purchases.lifetime {
                            Button("Pay once instead: \(lifetime.displayPrice)") {
                                Task {
                                    await purchases.buy(lifetime)
                                    if purchases.ownsLifetime { withAnimation(Motion.change(reduceMotion)) { unlocked = true } }
                                }
                            }
                            .buttonStyle(SecondaryFillStyle())
                            .disabled(purchases.operation != .idle)
                            .accessibilityIdentifier("pro.lifetime")
                        }
                        message
                        links
                    } else {
                        reasons
                        plans
                        message
                        if !pinsFooter { footer }
                    }
                }
                .padding(.horizontal, Inset.page)
                .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { wordsHeight = $0 }
            }
            .padding(.bottom, Space.beside)
        }
        .scrollBounceBehavior(.basedOnSize)
        .ignoresSafeArea(edges: .top)
        .safeAreaInset(edge: .bottom, spacing: 0) {
            if pinsFooter {
                footer
                    .padding(.horizontal, Inset.page)
                    .padding(.top, Space.beside)
                    .background(Palette.card)
                    .overlay(alignment: .top) { Rectangle().fill(Palette.hairline).frame(height: Stroke.hairline) }
                    .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { footerHeight = $0 }
            }
        }
        // The page's height without the home indicator.
        .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { pageHeight = $0 }
    }

    private var pictureHeight: CGFloat {
        guard pinsFooter, pageHeight > 0 else { return PlansTrail.tallest }
        let room = pageHeight - footerHeight - wordsHeight - Space.close - Space.beside
        return min(PlansTrail.tallest, max(PlansTrail.shortest, room))
    }

    private var eyebrow: Text {
        if purchases.hasPro { return Text("BoldShift Pro") }
        switch reason {
        case .own: return Text("BoldShift Pro · Your own challenges")
        case .browse: return Text("BoldShift Pro")
        case .preparation(let situation, _, _): return Text("BoldShift Pro · \(situation.title)")
        case .path(let path): return Text("BoldShift Pro · \(path.title)")
        case .event(let situation, let days, _):
            let name = EventPhase.counting(days: days ?? 0).heading(for: situation).title
            return days.map { Text("\(Text(name)) · \(EventPhase.daysToGo($0))") } ?? Text("BoldShift Pro · \(Text(name))")
        case .climb: return completed == 7 ? Text("Camp 1 reached") : Text("BoldShift Pro")
        }
    }

    private var heading: String {
        if purchases.hasPro { return String(localized: "You're on BoldShift Pro.") }
        switch reason {
        case .browse: return profile.preferredSituation?.plansHeading ?? String(localized: "More ways to practise")
        case .own: return String(localized: "More room for your own challenges")
        case .preparation: return String(localized: "Prepare at your own pace")
        case .path: return String(localized: "Open all three paths")
        case .event(let situation, let days, _):
            if days == nil { return String(localized: "Practise at your own pace") }
            return switch situation {
            case .presentation: String(localized: "A small step a day until your presentation")
            case .interview: String(localized: "A small step a day until your interview")
            case .group: String(localized: "A small step a day until your meeting")
            case .conversation, .boundary, .call: String(localized: "A small step a day until you're ready")
            }
        case .climb: break
        }
        if completed == 60 { return String(localized: "You reached the summit.\nReady for another trail?") }
        if completed == 7 { return String(localized: "You did 7 brave steps.\nReady for the next 7?") }
        if completed > 7 { return String(localized: "You did \(completed) brave steps.\nReady for more?") }
        return profile.preferredSituation?.plansHeading ?? String(localized: "The first camp is free.\nPro opens the rest.")
    }

    /// Explain what Pro opens, without using private reflection ratings to sell.
    @ViewBuilder private var reasons: some View {
        switch reason {
        case .climb: climbReasons
        case .browse:
            VStack(alignment: .leading, spacing: Space.close) {
                self.reason(.summit, "All 60 steps on every path")
                if completed < 60, !isShort { nextCamp }
                self.reason(.journal, "Your journal and rehearsals stay free")
            }
        case .preparation(_, let length, let remaining):
            VStack(alignment: .leading, spacing: Space.close) {
                if remaining < length.rawValue {
                    fact("Your program", Text("\(remaining) of \(length.rawValue) practices left"))
                } else {
                    fact("Your program", Text("\(length.rawValue) practice days"))
                }
                self.reason(.days, "Take breaks and resume whenever you're ready")
                self.reason(.journal, "Your completed practices stay in Growth")
            }
        case .own(let waiting):
            VStack(alignment: .leading, spacing: Space.close) {
                if let waiting { fact("Still waiting, still free", Text(waiting)) }
                self.reason(.own, "More than one personal challenge at a time")
                if !isShort { self.reason(.summit, "All 60 steps on every path") }
                self.reason(.flag, "One at a time stays free")
            }
        case .path:
            VStack(alignment: .leading, spacing: Space.close) {
                if let free = profile.freePaths, free.count == 2 {
                    fact("Stays free", Text("\(free[0].title) and \(free[1].title)"))
                }
                self.reason(.summit, "All 60 steps on every path")
                self.reason(.paths, "Switch paths any time")
            }
        case .event(_, let days, let steps):
            VStack(alignment: .leading, spacing: Space.close) {
                if days != nil {
                    fact("Ready for you", Text(steps == 1 ? "1 step before the day" : "\(steps) steps before the day"))
                    self.reason(.days, "Counting down the days stays free")
                } else {
                    fact("Ready for you", Text(steps == 1 ? "1 planned practice" : "\(steps) planned practices"))
                    self.reason(.journal, "Your completed practices stay in Growth")
                }
            }
        }
    }

    private func fact(_ eyebrow: LocalizedStringKey, _ line: Text) -> some View {
        VStack(alignment: .leading, spacing: Space.tight) {
            Text(eyebrow).typography(.caption).textCase(.uppercase).tracking(0.5)
                .foregroundStyle(Palette.goldText)
            line.typography(.cardTitle)
        }
        .fixedSize(horizontal: false, vertical: true)
        .padding(Inset.button)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Palette.goldTint, in: RoundedRectangle(cornerRadius: Metrics.chipCardRadius))
        .accessibilityElement(children: .combine)
    }

    @ViewBuilder private var nextCamp: some View {
        if let next = facts.nextCamp { reason(.camp, "Next camp: \(campName(next))") } else { reason(.flag, "Next stop: the summit") }
    }

    /// Once the free camp is behind them, the next step by name (board 255).
    private var climbReasons: some View {
        let next = (7..<60).contains(completed) ? model.next(for: profile) : nil
        return VStack(alignment: .leading, spacing: Space.close) {
            if let next { fact("Next: Step \(next.day)", Text(next.title)) }
            if next == nil || !isShort {
                reason(.summit, completed < 7 ? "53 more steps on every path"
                       : completed < 60 ? "\(60 - completed) more steps to the summit" : "Every step on all three paths")
            }
            if completed < 60, next == nil, !isShort { nextCamp }
            // With a step to name there's no room for this one; the terms say their steps and journal stay.
            if next == nil { reason(.journal, "Your journal and rehearsals stay free") }
        }
    }

    private func reason(_ picture: ClimbPicture.Kind, _ text: LocalizedStringKey) -> some View {
        HStack(alignment: dynamicTypeSize.isAccessibilitySize ? .top : .center, spacing: Space.beside) {
            ClimbPicture(kind: picture)
            Text(text).typography(.label).fixedSize(horizontal: false, vertical: true)
        }
        .accessibilityElement(children: .combine)
    }

    @ViewBuilder private var message: some View {
        if let message = purchases.message {
            Text(message).typography(.caption).foregroundStyle(Palette.inkSecondary)
        }
    }

    private var footer: some View {
        VStack(spacing: Space.close) {
            if let chosen {
                let kind = ProProduct(rawValue: chosen.id)
                Button(kind == .monthly ? "Subscribe for \(chosen.displayPrice) a month"
                       : kind == .weekly ? "Subscribe for \(chosen.displayPrice) a week" : "Get Lifetime for \(chosen.displayPrice)") {
                    Task { await purchases.buy(chosen) }
                }
                .buttonStyle(PrimaryFillStyle(path: path))
                .disabled(purchases.operation != .idle)
                if kind == .monthly {
                    terms("Renews at \(chosen.displayPrice) a month until you cancel in Apple settings. Your steps and journal stay yours.")
                } else if kind == .weekly {
                    terms("Renews at \(chosen.displayPrice) a week until you cancel in Apple settings. Your steps and journal stay yours.")
                } else {
                    terms("Pay once. Nothing to cancel.")
                        // As tall as a subscription's terms, so choosing a plan never moves the page.
                        .lineLimit(2...)
                }
            } else if asked, purchases.operation != .loading {
                Button("Try again") { Task { await purchases.loadProducts() } }
                    .buttonStyle(PrimaryFillStyle(path: path))
                    .disabled(purchases.operation != .idle)
                terms("Your free steps still work.")
            }
            links
        }
    }

    private var monthlySaving: Int? {
        let monthly = purchases.product(.monthly), weekly = purchases.product(.weekly)
        return PlansComparison.monthlySaving(monthly: monthly?.price, currency: monthly?.priceFormatStyle.currencyCode,
                                             weekly: weekly?.price, weeklyCurrency: weekly?.priceFormatStyle.currencyCode)
    }

    private func terms(_ text: LocalizedStringKey) -> some View {
        Text(text).typography(.caption).foregroundStyle(Palette.inkSecondary)
            .multilineTextAlignment(.center)
            .fixedSize(horizontal: false, vertical: true)
            .frame(maxWidth: .infinity)
    }

    private var links: some View {
        let layout = dynamicTypeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(spacing: Space.close))
            : AnyLayout(HStackLayout(spacing: Space.beside))
        return layout {
            Button { Task { await purchases.restore() } } label: { linkLabel("Restore") }
                .disabled(purchases.operation != .idle)
            Button { managing = true } label: { linkLabel("Manage") }
                .disabled(purchases.operation != .idle)
            Link(destination: ProLinks.terms) { linkLabel("Terms") }
            Button { showingPrivacy = true } label: { linkLabel("Privacy") }
        }
        .typography(.caption)
        .underline()
        .foregroundStyle(Palette.inkSecondary)
        .frame(maxWidth: .infinity, minHeight: Metrics.minTapTarget)
    }

    /// The word is small; what takes the tap is a full fingertip.
    private func linkLabel(_ title: LocalizedStringKey) -> some View {
        Text(title)
            .frame(minWidth: Metrics.minTapTarget, minHeight: Metrics.minTapTarget)
            .contentShape(Rectangle())
    }

    // MARK: After buying

    /// Board 287: Lifetime doesn't stop a subscription, so say it before they pay twice.
    private var stillRenews: some View {
        VStack(alignment: .leading, spacing: Space.tight) {
            Text("One thing left").typography(.label)
            Text(purchases.renewing == .weekly ? "Your Weekly plan still renews. Turn it off so you don't pay twice."
                 : "Your Monthly plan still renews. Turn it off so you don't pay twice.").typography(.body)
        }
        .fixedSize(horizontal: false, vertical: true)
        .padding(Inset.button)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Palette.goldTint, in: RoundedRectangle(cornerRadius: Metrics.chipCardRadius))
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("pro.renewing")
    }

    /// Opens Apple's page; only that can end it.
    private func turnOff(_ plan: ProProduct) -> some View {
        Button(plan == .weekly ? "Turn off Weekly" : "Turn off Monthly") { managing = true }
    }

    private var thanks: some View {
        let next = model.next(for: profile)
        let ready = model.day(for: profile).map { profile.availability(on: path, today: $0, entitled: true) } == .ready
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
                if purchases.renewing != nil {
                    stillRenews
                } else if let next, backTitle == nil, !dynamicTypeSize.isAccessibilitySize {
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
                if let renewing = purchases.renewing {
                    VStack(spacing: Space.close) {
                        turnOff(renewing).buttonStyle(PrimaryFillStyle(path: path))
                        QuietButton(title: "I'll do it later") { dismiss() }
                    }
                } else if let backTitle {
                    Button(backTitle) { dismiss() }
                        .buttonStyle(PrimaryFillStyle(path: path))
                } else if let next, ready {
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

    // MARK: Plan cards

    @ViewBuilder private var plans: some View {
        if purchases.products.isEmpty {
            if asked, purchases.operation != .loading {
                VStack(alignment: .leading, spacing: Space.tight) {
                    Text("The prices didn't load").typography(.label)
                    Text("Check your connection and try again. Nothing was charged.")
                        .typography(.caption).foregroundStyle(Palette.inkSecondary)
                }
                .fixedSize(horizontal: false, vertical: true)
                .padding(Inset.button)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(Palette.ground, in: RoundedRectangle(cornerRadius: Metrics.chipCardRadius))
                .accessibilityElement(children: .combine)
            } else {
                ProgressView("Loading plans").frame(maxWidth: .infinity)
            }
        } else {
            // Side by side while a price fits half the width.
            let layout = dynamicTypeSize > .xLarge
                ? AnyLayout(VStackLayout(spacing: Space.beside)) : AnyLayout(HStackLayout(spacing: Space.beside))
            VStack(spacing: Space.close) {
                layout {
                    ForEach(purchases.products.filter { $0.type == .autoRenewable || dynamicTypeSize.isAccessibilitySize }) { plan($0) }
                }
                .fixedSize(horizontal: false, vertical: true)
                if !dynamicTypeSize.isAccessibilitySize, let lifetime = purchases.lifetime { lifetimeRow(lifetime) }
            }
            // Room for the part of the tag that sits above the card.
            .padding(.top, monthlySaving == nil ? 0 : dynamicTypeSize.isAccessibilitySize ? Space.hero : Space.close)
            if purchases.products.count < ProProduct.plans.count {
                Button("Reload plans") { Task { await purchases.loadProducts() } }
                    .buttonStyle(SecondaryFillStyle())
                    .disabled(purchases.operation != .idle)
            }
        }
    }

    private func mark(_ on: Bool) -> some View {
        Image(systemName: on ? "checkmark.circle.fill" : "circle").font(.title3)
            .foregroundStyle(on ? Palette.accent(for: path) : Palette.disabledMark)
            .accessibilityHidden(true)
    }

    /// Lifetime as one line under the two plans. At accessibility sizes it's a card like them.
    private func lifetimeRow(_ product: Product) -> some View {
        let on = product.id == chosen?.id
        return choice(product, on: on) {
            HStack(spacing: Space.close) {
                mark(on)
                Text("Or pay once: Lifetime").typography(.label)
                Spacer(minLength: Space.close)
                Text(product.displayPrice).typography(.label)
            }
            .fixedSize(horizontal: false, vertical: true)
            .padding(.horizontal, Inset.button)
            .frame(maxWidth: .infinity, minHeight: Metrics.minTapTarget)
            .foregroundStyle(Palette.ink)
            .contentShape(Rectangle())
            .background { if on { Color.clear.choiceSurface(true, path: path) } }
        }
    }

    private func choice(_ product: Product, on: Bool, @ViewBuilder label: () -> some View) -> some View {
        let label = label()
        return Button { chosenID = product.id } label: { label }
            .buttonStyle(PressableButtonStyle())
            .accessibilityAddTraits(on ? .isSelected : [])
            .accessibilityIdentifier("pro.plan.\(product.id)")
            .disabled(purchases.operation != .idle)
    }

    private func plan(_ product: Product) -> some View {
        let on = product.id == chosen?.id, kind = ProProduct(rawValue: product.id)
        return choice(product, on: on) {
            VStack(alignment: .leading, spacing: Space.tight) {
                HStack(spacing: Space.close) {
                    Text(kind == .monthly ? "Monthly" : kind == .weekly ? "Weekly" : "Lifetime").typography(.label)
                    Spacer(minLength: 0)
                    mark(on)
                }
                ViewThatFits(in: .horizontal) {
                    HStack(alignment: .firstTextBaseline, spacing: Space.tight) { price(product, kind) }
                    VStack(alignment: .leading, spacing: 0) { price(product, kind) }
                }
                Text(kind == .monthly ? "For the whole climb" : kind == .weekly ? "For one big moment" : "Or pay once")
                    .typography(.caption).foregroundStyle(Palette.inkSecondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .padding(.horizontal, Inset.button).padding(.vertical, Inset.row)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            .foregroundStyle(Palette.ink)
            .choiceSurface(on, path: path)
            .overlay(alignment: .topLeading) {
                if kind == .monthly, let saving = monthlySaving {
                    Text("Save \(saving)%").typography(.caption).foregroundStyle(Palette.onGold)
                        .accessibilityLabel("Save \(saving)% compared with paying weekly")
                        .lineLimit(1).minimumScaleFactor(0.7)
                        .padding(.horizontal, Space.close).padding(.vertical, Space.tight)
                        .background(Palette.gold, in: Capsule())
                        .padding(.horizontal, Inset.button)
                        // Ends where the plan's name begins, whatever the text size. An alignment guide is lost inside an `if`.
                        .visualEffect { tag, geometry in tag.offset(y: Inset.row - geometry.size.height) }
                }
            }
        }
    }

    @ViewBuilder private func price(_ product: Product, _ kind: ProProduct?) -> some View {
        Text(product.displayPrice).typography(.title).lineLimit(1).minimumScaleFactor(0.7)
        if kind?.isSubscription == true {
            Text(kind == .weekly ? "a week" : "a month").typography(.caption).foregroundStyle(Palette.inkSecondary)
        }
    }
}

/// Boards 186 and 187: the welcome price, once the plans have been closed.
struct WelcomeOfferSheet: View {
    let model: AppModel
    let profile: Profile
    var backTitle: LocalizedStringKey? = nil
    /// Decided when it opened: the count has moved on by the time it's read.
    let isLast: Bool
    @State private var height: CGFloat = 0
    @Environment(\.dismiss) private var dismiss
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    private var purchases: PurchaseManager { model.purchases }
    private var path: Path { profile.selectedPath }

    var body: some View {
        Group {
            if purchases.hasPro {
                ProView(model: model, profile: profile, backTitle: backTitle, bought: true)
            } else { offer }
        }
        .presentationDetents(purchases.hasPro || dynamicTypeSize.isAccessibilitySize || height <= 0 ? [.large] : [.height(height)])
        .interactiveDismissDisabled(purchases.operation == .purchasing)
    }

    private var offer: some View {
        ScrollView {
            VStack(spacing: Space.section) {
                VStack(spacing: Space.close) {
                    PipView(size: PipSize.medium, mood: isLast ? .relieved : .happy)
                    Text(isLast ? "One last time, the welcome price" : "A welcome price for you")
                        .typography(.display).accessibilityAddTraits(.isHeader)
                    Text(isLast ? "After this I won't bring it up again. Your free steps stay free."
                         : "All 60 steps on every path. Pay once and keep it.")
                        .typography(.body).foregroundStyle(Palette.inkSecondary)
                }
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
                if let welcome = purchases.welcome { price(welcome) }
                VStack(spacing: Space.close) {
                    if let message = purchases.message {
                        Text(message).typography(.caption).foregroundStyle(Palette.inkSecondary)
                            .multilineTextAlignment(.center).fixedSize(horizontal: false, vertical: true)
                    }
                    if let welcome = purchases.welcome {
                        Button("Get Lifetime for \(welcome.displayPrice)") { Task { await purchases.buy(welcome) } }
                            .buttonStyle(PrimaryFillStyle(path: path))
                            .disabled(purchases.operation != .idle || purchases.awaitingApproval)
                    }
                    QuietButton(title: "No thanks") { dismiss() }
                        .disabled(purchases.operation == .purchasing)
                    Text("No subscription, nothing to cancel.").typography(.caption).foregroundStyle(Palette.inkSecondary)
                        .multilineTextAlignment(.center).fixedSize(horizontal: false, vertical: true)
                }
            }
            .frame(maxWidth: .infinity)
            .padding(.horizontal, Inset.page)
            .padding(.top, Space.section)
            .padding(.bottom, Space.beside)
            .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { height = $0 }
        }
        .scrollBounceBehavior(.basedOnSize)
        .foregroundStyle(Palette.ink)
        .background(Palette.card.ignoresSafeArea())
        .floatingSheetStyle()
        .presentationDragIndicator(.visible)
    }

    /// Both prices come from the App Store.
    private func price(_ welcome: Product) -> some View {
        let layout = dynamicTypeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: Space.close)) : AnyLayout(HStackLayout(spacing: Space.beside))
        return layout {
            VStack(alignment: .leading, spacing: Space.tight) {
                Text("Lifetime").typography(.label)
                if let lifetime = purchases.lifetime {
                    // The price they just saw on the plans page.
                    Text("Regular price \(Text(lifetime.displayPrice).strikethrough())").typography(.caption).foregroundStyle(Palette.inkSecondary)
                }
            }
            if !dynamicTypeSize.isAccessibilitySize { Spacer(minLength: 0) }
            Text(welcome.displayPrice).typography(.display)
        }
        .fixedSize(horizontal: false, vertical: true)
        .padding(Inset.card)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Palette.goldTint, in: RoundedRectangle(cornerRadius: Metrics.chipCardRadius))
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("welcome.price")
    }
}

/// The plans page as a sheet, then the welcome price if it's due. One sheet at a time.
private struct PlansSheets: ViewModifier {
    @Binding var isPresented: Bool
    let model: AppModel
    let profile: Profile
    let reason: PlansReason
    let backTitle: LocalizedStringKey?
    let holdsRoute: Bool
    let onDismiss: () -> Void
    private enum Stage: Identifiable {
        case plans(PlansReason), welcome(last: Bool)
        var id: String { if case .plans = self { "plans" } else { "welcome" } }
    }
    @State private var stage: Stage?
    @State private var plansOpen = false

    func body(content: Content) -> some View {
        content
            .onChange(of: isPresented, initial: true) { _, shown in
                if shown {
                    if stage == nil { plansOpen = true; stage = .plans(reason) }
                } else { stage = nil }
            }
            .sheet(item: $stage, onDismiss: closed) { stage in
                let sheet = Group {
                    switch stage {
                    case .plans(let entry): ProView(model: model, profile: profile, backTitle: backTitle, reason: entry)
                    case .welcome(let last): WelcomeOfferSheet(model: model, profile: profile, backTitle: backTitle, isLast: last)
                    }
                }
                if holdsRoute { sheet.holdClimbRoute(model) } else { sheet }
            }
    }

    private func closed() {
        if plansOpen {
            plansOpen = false
            if let last = model.plansClosed() { stage = .welcome(last: last); return }
        }
        isPresented = false
        onDismiss()
    }
}

extension View {
    func plansSheet(isPresented: Binding<Bool>, model: AppModel, profile: Profile, reason: PlansReason = .browse,
                    backTitle: LocalizedStringKey? = nil, holdsRoute: Bool = false, onDismiss: @escaping () -> Void = {}) -> some View {
        modifier(PlansSheets(isPresented: isPresented, model: model, profile: profile, reason: reason,
                             backTitle: backTitle, holdsRoute: holdsRoute, onDismiss: onDismiss))
    }
}

/// The trail as a picture: the path colour is walked, gold is what's ahead, and Pip stands where
/// they are. Drawn on a 390 x 270 board and scaled to the page's width. Decoration only: the
/// words below it say the same.
private struct PlansTrail: View {
    let path: Path
    let completed: Int
    let height: CGFloat
    @Environment(\.colorScheme) private var colorScheme
    /// At `shortest` Pip and the camps he has reached still fit; the summit goes first.
    static let tallest: CGFloat = 270, shortest: CGFloat = 130

    private enum Spot { case start, camp, summit }
    private var spot: Spot { completed >= 60 ? .summit : completed >= 7 ? .camp : .start }
    private var index: Int { switch spot { case .start: 0; case .camp: 1; case .summit: 5 } }
    private var walked: CGFloat { switch spot { case .start: 0.2; case .camp: 0.37; case .summit: 0.92 } }

    private static let board = CGSize(width: 390, height: 270)
    private static let stops = [(62, 232), (140, 214), (196, 184), (232, 150), (262, 118), (290, 86)]
        .map { CGPoint(x: $0.0, y: $0.1) }
    private static let trail = SwiftUI.Path { p in
        p.move(to: CGPoint(x: -6, y: 258))
        var handle = CGPoint(x: 24, y: 246)
        let ends = stops + [CGPoint(x: 314, y: 54)]
        let handles = [(42, 238), (118, 222), (180, 196), (222, 162), (252, 130), (282, 98), (306, 66)]
        for (end, second) in zip(ends, handles) {
            let control = CGPoint(x: second.0, y: second.1)
            p.addCurve(to: end, control1: handle, control2: control)
            handle = CGPoint(x: end.x * 2 - control.x, y: end.y * 2 - control.y)
        }
    }

    var body: some View {
        Color.clear
            .frame(height: height)
            .overlay {
                GeometryReader { geometry in
                    // Wide enough to fill the page; what doesn't fit is cut from the top.
                    let scale = geometry.size.width / Self.board.width
                    scene
                        .frame(width: Self.board.width, height: Self.board.height)
                        .scaleEffect(scale, anchor: .topLeading)
                        .offset(y: height - Self.board.height * scale)
                }
            }
            .background(Palette.skyTop)
            .clipped()
            .dynamicTypeSize(.large) // a picture: its labels scale with the page, not the text
            .accessibilityHidden(true)
    }

    private var scene: some View {
        ZStack(alignment: .topLeading) {
            LinearGradient(colors: [Palette.skyTop, Palette.skyBottom], startPoint: .top, endPoint: .bottom)
            Canvas { context, _ in draw(context) }
            let foot = Self.stops[index]
            let size: CGFloat = spot == .summit ? 88 : 112
            PipView(size: size, mood: spot == .start ? .happy : .celebrating, part: .whole)
                .position(x: foot.x, y: foot.y - size * 0.45)
            if spot == .start { chip("Camp 1 · free", Palette.card, Palette.ink).position(x: 206, y: 238) }
            if completed == 7 { chip("Camp 2 · next", Palette.goldTint, Palette.goldText).position(x: 268, y: 206) }
        }
    }

    private func chip(_ text: LocalizedStringKey, _ fill: Color, _ ink: Color) -> some View {
        Text(text).typography(.caption).foregroundStyle(ink)
            .fixedSize()
            .padding(.horizontal, Inset.chip).padding(.vertical, Space.tight)
            .background(fill, in: Capsule())
            .elevation(.raised)
    }

    private func draw(_ context: GraphicsContext) {
        let size = Self.board
        if colorScheme == .dark { NightSky.draw(in: context, scale: 1) }
        context.fill(SwiftUI.Path(ellipseIn: CGRect(x: 52, y: 58, width: 68, height: 68)), with: .color(Palette.sun))
        context.fill(SwiftUI.Path { p in
            p.move(to: CGPoint(x: 0, y: 290)); p.addLine(to: CGPoint(x: 0, y: 206))
            p.addQuadCurve(to: CGPoint(x: 130, y: 160), control: CGPoint(x: 70, y: 178))
            p.addQuadCurve(to: CGPoint(x: 236, y: 92), control: CGPoint(x: 190, y: 130))
            p.addLine(to: CGPoint(x: 304, y: 44))
            p.addQuadCurve(to: CGPoint(x: 324, y: 48), control: CGPoint(x: 314, y: 38))
            p.addLine(to: CGPoint(x: 390, y: 104)); p.addLine(to: CGPoint(x: 390, y: 290))
        }, with: .color(Palette.hillMid))
        context.fill(SwiftUI.Path { p in
            p.move(to: CGPoint(x: 0, y: 290)); p.addLine(to: CGPoint(x: 0, y: 262))
            p.addQuadCurve(to: CGPoint(x: 226, y: 246), control: CGPoint(x: 120, y: 232))
            p.addQuadCurve(to: CGPoint(x: 390, y: 212), control: CGPoint(x: 332, y: 260))
            p.addLine(to: CGPoint(x: 390, y: 290))
        }, with: .color(Palette.hillSlope))
        // The hill melts into the page; the trail, stones and Pip above it stay crisp.
        let fade = [(0, 0), (0.25, 0.1), (0.5, 0.4), (0.75, 0.8), (0.94, 1), (1, 1)]
            .map { Gradient.Stop(color: Palette.card.opacity($0.1), location: $0.0) }
        context.fill(SwiftUI.Path(CGRect(x: 0, y: 194, width: size.width, height: 76)),
                     with: .linearGradient(Gradient(stops: fade), startPoint: CGPoint(x: 0, y: 194), endPoint: CGPoint(x: 0, y: 270)))
        context.stroke(Self.trail, with: .color(Palette.road), style: StrokeStyle(lineWidth: 17, lineCap: .round))
        context.stroke(Self.trail.trimmedPath(from: walked, to: 1), with: .color(Palette.gold),
                       style: StrokeStyle(lineWidth: 6, lineCap: .round, dash: [5, 12]))
        context.stroke(Self.trail.trimmedPath(from: 0, to: walked), with: .color(Palette.accent(for: path)),
                       style: StrokeStyle(lineWidth: 6, lineCap: .round))
        for (i, stop) in Self.stops.enumerated() {
            let r = 17 - CGFloat(i) * 1.4, lit = i <= index
            func stone(_ y: CGFloat, _ color: Color) {
                context.fill(SwiftUI.Path(ellipseIn: CGRect(x: stop.x - r, y: y - r * 0.43, width: r * 2, height: r * 0.86)), with: .color(color))
            }
            stone(stop.y + 4, lit ? Palette.platformSide : Palette.stopSide)
            stone(stop.y, lit ? Palette.gold : Palette.stone)
        }
        context.stroke(SwiftUI.Path { $0.move(to: CGPoint(x: 316, y: 56)); $0.addLine(to: CGPoint(x: 316, y: 14)) },
                       with: .color(Palette.pole), style: StrokeStyle(lineWidth: 4, lineCap: .round))
        let flag = SwiftUI.Path { p in
            p.move(to: CGPoint(x: 316, y: 14)); p.addLine(to: CGPoint(x: 340, y: 23)); p.addLine(to: CGPoint(x: 316, y: 32)); p.closeSubpath()
        }
        context.fill(flag, with: .color(Palette.gold))
        context.stroke(flag, with: .color(Palette.pole), style: StrokeStyle(lineWidth: 3, lineJoin: .round))
    }
}
