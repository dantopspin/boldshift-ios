import Foundation

/// Product IDs are proposed for App Store Connect setup. Only verified StoreKit
/// transactions for these IDs may be converted to an access grant.
public enum ProProduct: String, CaseIterable, Sendable {
    case monthly = "com.dantopspin.boldshift.pro.monthly"
    case lifetime = "com.dantopspin.boldshift.pro.lifetime"
    /// The same lifetime access at the welcome price. Never listed on the plans page.
    case welcome = "com.dantopspin.boldshift.pro.lifetime.welcome"
    /// The same lifetime access at the launch price. While the App Store offers it, it takes
    /// Lifetime's place on the plans page; ending it there needs no app update.
    case launch = "com.dantopspin.boldshift.pro.lifetime.launch"
    /// What the plans page sells.
    public static let plans: [ProProduct] = [.monthly, .lifetime]
}

/// The user's explicit reason for opening plans. No data is persisted or sent.
public enum PlansReason: Equatable, Sendable {
    case climb
    case browse
    case own(String?)
    case event(PracticeSituation, days: Int?, steps: Int)
    case preparation(PracticeSituation, length: PreparationLength, remaining: Int)
    case path(Path)
}

/// The welcome price: once the free camp is earned and the plans are closed without buying,
/// wherever they were opened, on three different days at most, then never again.
public struct WelcomeOffer: Equatable, Sendable {
    public static let limit = 3
    public let shown: Int
    public let lastDay: Int?
    public init(shown: Int, lastDay: Int?) {
        self.shown = max(shown, 0)
        self.lastDay = lastDay
    }
    /// The one about to show, or on screen, is the last.
    public var isLast: Bool { shown == Self.limit - 1 }
    /// Only after the free camp is earned, on any path, and never at the summit.
    public func canFollowPlans(to profile: Profile, today: Int) -> Bool {
        guard Path.allCases.contains(where: { profile.progress(for: $0).completedCount >= 7 }),
              !profile.progress(for: profile.selectedPath).reachedSummit else { return false }
        return canShow(to: profile, today: today)
    }

    /// Never twice a day, on the day of their event, or on a day something felt hard.
    /// Internal: the app asks `canFollowPlans`, which also checks the camp.
    func canShow(to profile: Profile, today: Int) -> Bool {
        guard shown < Self.limit, lastDay.map({ $0 < today }) ?? true else { return false }
        let repeatEventToday = profile.repeatPlans.contains { $0.eventDay == today && $0.stoppedDay == nil }
        return profile.eventPhase(today: today) != .today && !repeatEventToday && !profile.feltHard(on: today)
    }
}

extension Profile {
    /// Something done that day was very nerve-racking, or harder than they guessed.
    func feltHard(on day: Int) -> Bool {
        let steps = Path.allCases.flatMap { progress(for: $0).completions }
            .contains { $0.dayOrdinal == day && ($0.rating == .hard || Self.hard(felt: $0.felt, guess: $0.expected)) }
        return steps || personalPractices.contains { $0.completedDay == day && Self.hard(felt: $0.felt, guess: $0.expected) }
    }
    private static func hard(felt: Nerves?, guess: Nerves?) -> Bool {
        guard let felt else { return false }
        return felt == .very || (guess.map { felt > $0 } ?? false)
    }
}
public struct ProGrant: Equatable, Sendable {
    public let product: ProProduct
    public let expiration: Date?
    public let revoked: Bool
    public let upgraded: Bool
    public let gracePeriodExpiration: Date?
    public init(product: ProProduct, expiration: Date?, revoked: Bool = false, upgraded: Bool = false, gracePeriodExpiration: Date? = nil) {
        self.product = product
        self.expiration = expiration
        self.revoked = revoked
        self.upgraded = upgraded
        self.gracePeriodExpiration = gracePeriodExpiration
    }
    private var hasExpectedShape: Bool {
        switch product {
        case .monthly: expiration != nil
        case .lifetime, .welcome, .launch: expiration == nil && gracePeriodExpiration == nil
        }
    }
    public func allowsAccess(at date: Date) -> Bool {
        guard hasExpectedShape, !revoked, !upgraded else { return false }
        switch product {
        case .monthly:
            guard let expiration else { return false }
            return expiration > date || (gracePeriodExpiration.map { $0 > date } ?? false)
        case .lifetime, .welcome, .launch: return expiration == nil && gracePeriodExpiration == nil
        }
    }

    /// The caller must first verify the transaction and reconcile current
    /// entitlements. A positive transaction is acknowledged only after the
    /// matching product is actually enabled, not because a different Pro
    /// product happens to be active. Negative updates can be acknowledged
    /// after reconciliation; a nominally expired subscription may still be
    /// in grace, so an unresolved one remains unfinished.
    public func canFinish(after current: [ProGrant], at date: Date) -> Bool {
        hasExpectedShape && (revoked || upgraded || current.contains { $0.product == product && $0.allowsAccess(at: date) })
    }
}

public struct ReminderTime: Equatable, Sendable {
    public let hour: Int
    public let minute: Int
    public init?(hour: Int, minute: Int) {
        guard (0...23).contains(hour), (0...59).contains(minute) else { return nil }
        self.hour = hour
        self.minute = minute
    }
    public static let requestID = "boldshift.daily.practice"
}

/// The days the daily reminder rings: one-off reminders for the next two weeks, starting
/// tomorrow when today's step is done. Opening the app renews them, so after two weeks away
/// they stop by themselves.
public enum ReminderPlan {
    public static let days = 14

    /// The words for every day without a named step (`NamedStep`): no notification-open
    /// tracking, no progress or path content, and no change to the chosen reminder time.
    public enum Tone: Int, CaseIterable, Hashable, Sendable {
        case smallStep, privatePractice, welcome, ownPace
    }

    /// Stable over renewals, DST changes and relaunches. Rotate by the local
    /// civil day, not request index, so rescheduling doesn't restart the sequence.
    public static func tone(for date: Date, calendar: Calendar) -> Tone {
        var gregorian = Calendar(identifier: .gregorian)
        gregorian.timeZone = calendar.timeZone
        guard let anchor = gregorian.date(from: DateComponents(year: 2001, month: 1, day: 1)),
              let day = gregorian.dateComponents([.day], from: anchor, to: gregorian.startOfDay(for: date)).day
        else { return .smallStep }
        let choices = Tone.allCases
        return choices[(day % choices.count + choices.count) % choices.count]
    }

    public static func dates(at time: ReminderTime, now: Date, calendar: Calendar, doneToday: Bool,
                             quietUntil: Date? = nil) -> [Date] {
        let today = calendar.startOfDay(for: now)
        // One spare day, for when today's time has passed or today's step is done.
        let candidates = (0...(days + 1)).compactMap { offset -> Date? in
            guard !(offset == 0 && doneToday && quietUntil == nil),
                  let day = calendar.date(byAdding: .day, value: offset, to: today),
                  // A time skipped by a clock change moves to the next valid minute that day.
                  let date = calendar.date(bySettingHour: time.hour, minute: time.minute, second: 0, of: day),
                  date > now, quietUntil.map({ date >= $0 }) ?? true else { return nil }
            return date
        }
        return Array(candidates.prefix(days))
    }
}

/// The step a reminder calls by name, on one day only. Naming the same one day after day would nag.
public struct NamedStep: Equatable, Sendable {
    public let title: String
    /// They picked it themselves, rather than leaving it to Pip.
    public let picked: Bool
    /// The journey day it's for.
    public let day: Int

    /// The first reminder on its day, in the journey's own timezone.
    public func index(in dates: [Date], timezoneID: String) -> Int? {
        guard let policy = try? DayPolicy(timezoneID: timezoneID) else { return nil }
        return dates.firstIndex { (try? policy.ordinal(at: $0)) == day }
    }
}

extension Curriculum {
    /// The next step, for the day after the last one done. Nil when that day has passed, when the
    /// step isn't open to them, and on the day of their event, which has words of its own.
    public func namedStep(for profile: Profile, today: Int, entitled: Bool) -> NamedStep? {
        let path = profile.selectedPath, progress = profile.progress(for: path)
        guard let last = Path.allCases.compactMap({ profile.progress(for: $0).completions.last?.dayOrdinal }).max(),
              (today - 1...today).contains(last), !progress.reachedSummit,
              entitled || progress.completedCount < 7, profile.access(to: path, entitled: entitled) != .locked,
              profile.event.map({ $0.outcome != nil || $0.eventDay != last + 1 }) ?? true,
              let step = resolved(profile: profile, path: path, day: progress.completedCount + 1) else { return nil }
        return NamedStep(title: step.title, picked: profile.pickedNext(for: path), day: last + 1)
    }
}

/// Two disjoint sets of notification IDs let the app stage a replacement
/// before cancelling the last known good plan. At most 28 daily requests exist.
public enum ReminderBank: String, CaseIterable, Sendable {
    case a, b
    public var other: ReminderBank { self == .a ? .b : .a }
    public var dailyIDs: [String] { (0..<ReminderPlan.days).map { "\(ReminderTime.requestID).\(rawValue).\($0)" } }
    public var snoozeID: String { "\(ReminderTime.requestID).\(rawValue).later" }
    public var allIDs: [String] { dailyIDs + [snoozeID] }
    /// What to cancel once this bank holds the new plan. Renewing in the background keeps an
    /// "In an hour" the person asked for, whichever bank it's in; choosing a new time ends it.
    public func retiredIDs(keepingSnooze: Bool) -> [String] {
        Self.legacyIDs + other.dailyIDs + (keepingSnooze ? [] : Self.allCases.map(\.snoozeID))
    }
    public static var legacyIDs: [String] {
        [ReminderTime.requestID, "\(ReminderTime.requestID).later"] + (0..<ReminderPlan.days).map { "\(ReminderTime.requestID).\($0)" }
    }
    public static var ownedIDs: [String] { legacyIDs + allCases.flatMap(\.allIDs) }
}

/// Two paths are free, the third comes with Pro. A path counts from its first finished step, so
/// correcting a choice before that costs nothing.
public enum PathAccess: Equatable, Sendable {
    /// Theirs already, or nothing has been finished yet.
    case open
    /// Would be their second free path.
    case second
    /// Pro ended with all three begun: this would be the second one they keep.
    case keep
    case locked
}

extension Profile {
    public static let freePathLimit = 2
    /// Paths with at least one finished step.
    public var begunPaths: [Path] { Path.allCases.filter { progress(for: $0).completedCount > 0 } }
    /// The free paths, when there's no room for another.
    public var freePaths: [Path]? {
        let begun = begunPaths
        return begun.count > Self.freePathLimit ? keptPaths : begun.count == Self.freePathLimit ? begun : nil
    }

    public func access(to path: Path, entitled: Bool) -> PathAccess {
        if entitled || path == selectedPath { return .open }
        if let freePaths { return freePaths.contains(path) ? .open : .locked }
        let begun = begunPaths
        if begun.count > Self.freePathLimit { return .keep }
        return begun.isEmpty || begun.contains(path) ? .open : .second
    }

    /// Changes path, or refuses. Nothing on any path is ever lost.
    public mutating func switchPath(to path: Path, entitled: Bool) throws {
        switch access(to: path, entitled: entitled) {
        case .locked: throw JourneyError.locked
        case .keep: keptPaths = [selectedPath, path]
        case .open, .second: if entitled { keptPaths = nil }
        }
        selectedPath = path
    }
}

/// What the plans page can truthfully say about someone's own climb.
public struct PlansFacts: Equatable, Sendable {
    /// The camp Pro opens next. The first camp is free, so never below 2; nil past the last camp.
    public let nextCamp: Int?

    public init(progress: PathProgress) {
        let next = max(2, progress.completedCount / 7 + 1)
        nextCamp = next > 8 ? nil : next
    }
}

/// What the plans page may say about its prices, worked out from the store's own.
public enum PlansComparison {
    /// The first whole number of months that costs more than Lifetime. Nil when there's nothing fair
    /// or useful to say: a price or currency is missing, the currencies differ, or it takes over a year.
    public static func monthsAbove(lifetime: Decimal?, currency: String?, monthly: Decimal?, monthlyCurrency: String?) -> Int? {
        guard let lifetime, let monthly, let currency, currency == monthlyCurrency, monthly > 0, lifetime > monthly else { return nil }
        return (2...12).first { lifetime < monthly * Decimal($0) }
    }

    /// Whether the regular price may be crossed out: both prices are known, in one currency, and the
    /// launch price is really lower.
    public static func isReduced(from regular: Decimal, currency: String, to launch: Decimal, launchCurrency: String) -> Bool {
        currency == launchCurrency && launch > 0 && launch < regular
    }
}

/// The shared local audio session has one recording owner. Optional playback
/// never interrupts a recording, and a late teardown cannot release another owner.
public struct AudioCueGate: Sendable {
    private var owner: UUID?
    public init() {}
    public var allowsCue: Bool { owner == nil }

    public mutating func beginRecording(owner token: UUID) -> Bool {
        guard owner == nil else { return false }
        owner = token
        return true
    }

    public mutating func endRecording(owner token: UUID) {
        if owner == token { owner = nil }
    }
}
