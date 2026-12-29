import Foundation

/// Product IDs are proposed for App Store Connect setup. Only verified StoreKit
/// transactions for these IDs may be converted to an access grant.
public enum ProProduct: String, CaseIterable, Sendable {
    case monthly = "com.dantopspin.boldshift.pro.monthly"
    case lifetime = "com.dantopspin.boldshift.pro.lifetime"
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
        case .lifetime: expiration == nil && gracePeriodExpiration == nil
        }
    }
    public func allowsAccess(at date: Date) -> Bool {
        guard hasExpectedShape, !revoked, !upgraded else { return false }
        switch product {
        case .monthly:
            guard let expiration else { return false }
            return expiration > date || (gracePeriodExpiration.map { $0 > date } ?? false)
        case .lifetime: return expiration == nil && gracePeriodExpiration == nil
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

    /// A small, generic copy rotation: no notification-open tracking, no
    /// progress or path content, and no change to the chosen reminder time.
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

/// What Pro opens next on a path: up to two camps by number, then everything up to the summit.
public struct TrailAhead: Equatable, Sendable {
    public struct Camp: Equatable, Sendable, Identifiable {
        public let number: Int, first: Int, last: Int
        public var id: Int { number }
    }
    public let camps: [Camp]
    /// Camps after the ones listed, before the summit.
    public let moreCamps: Int
    /// First step of the last stretch; it always ends at 60.
    public let restFirst: Int

    public init(completed: Int) {
        // The first camp is free, so Pro always starts at camp 2.
        let done = min(max(completed, 7), 59)
        let next = done / 7 + 1
        camps = next > 8 ? [] : (next...min(next + 1, 8)).map {
            Camp(number: $0, first: max(done + 1, $0 * 7 - 6), last: $0 * 7)
        }
        moreCamps = max(0, 8 - (camps.last?.number ?? 8))
        restFirst = (camps.last?.last ?? done) + 1
    }
}

/// How soon one lifetime payment costs less than paying monthly, from the store's own prices.
public enum LifetimeValue {
    public static func months(lifetime: Decimal, monthly: Decimal) -> Int? {
        guard lifetime > 0, monthly > 0 else { return nil }
        var ratio = lifetime / monthly, rounded = Decimal()
        NSDecimalRound(&rounded, &ratio, 0, .up)
        let months = NSDecimalNumber(decimal: rounded).intValue
        return (2...24).contains(months) ? months : nil
    }
}
