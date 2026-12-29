import Foundation

/// A deliberately minimal, disposable Home Screen snapshot. It is not a
/// backup, a source of truth, or a way for an extension to write progress.
/// No path, exercise, notes, ratings, personal identifiers or photo references.
public struct WidgetProgressSnapshot: Codable, Equatable, Sendable {
    /// 2: sparks (steps and brave moments) instead of steps alone. An older file reads as none.
    public static let version = 2
    public static let maximumSparks = 100_000
    public static let maximumAge: TimeInterval = 48 * 60 * 60
    public static let maximumBytes = 2_048

    private let schema: Int
    public let generatedAt: Date
    public let homeDayEndsAt: Date
    public let sparks: Int
    public let doneToday: Bool

    public init?(generatedAt: Date, homeDayEndsAt: Date, sparks: Int, doneToday: Bool) {
        schema = Self.version
        self.generatedAt = generatedAt
        self.homeDayEndsAt = homeDayEndsAt
        self.sparks = sparks
        self.doneToday = doneToday
        guard isValid else { return nil }
    }

    private var isValid: Bool {
        let seconds = homeDayEndsAt.timeIntervalSince(generatedAt)
        return schema == Self.version && generatedAt.timeIntervalSinceReferenceDate.isFinite
            && homeDayEndsAt.timeIntervalSinceReferenceDate.isFinite
            && seconds > 0 && seconds <= 48 * 60 * 60
            && (0...Self.maximumSparks).contains(sparks)
            && (!doneToday || sparks > 0)
    }

    public struct Display: Equatable, Sendable {
        public let sparks: Int
        /// After the saved home-day boundary, only historical earned progress
        /// can be shown; we cannot assert a fresh day's completion state.
        public let doneToday: Bool?

        /// All visible elements (including pose and backdrop) derive from the
        /// same filtered projection. Nil is the generic shortcut.
        public func visible(familyAllowsProgress: Bool, privacyRedacted: Bool) -> Self? {
            familyAllowsProgress && !privacyRedacted ? self : nil
        }
    }

    public var expiresAt: Date { generatedAt.addingTimeInterval(Self.maximumAge) }

    public func display(at date: Date) -> Display? {
        guard isValid, date >= generatedAt, date < expiresAt else { return nil }
        return Display(sparks: sparks,
                       doneToday: date < homeDayEndsAt ? doneToday : nil)
    }

    /// WidgetKit can age the snapshot without launching the main application.
    /// Include the day boundary and hard expiry as explicit timeline entries.
    public func timelineDates(from now: Date) -> [Date] {
        guard display(at: now) != nil else { return [now] }
        return [now] + [homeDayEndsAt, expiresAt].filter { $0 > now && $0 <= expiresAt }.sorted()
            .reduce(into: [Date]()) { dates, date in if dates.last != date { dates.append(date) } }
    }

    public func matches(_ other: Self) -> Bool {
        homeDayEndsAt == other.homeDayEndsAt && sparks == other.sparks && doneToday == other.doneToday
    }

    public static func decode(_ bytes: Data) -> Self? {
        guard bytes.count <= maximumBytes, let value = try? JSONDecoder().decode(Self.self, from: bytes),
              value.isValid else { return nil }
        return value
    }

    /// No writes in the shared type. The application is the sole snapshot writer.
    public static func read(at url: URL) -> Self? {
        guard let size = try? url.resourceValues(forKeys: [.fileSizeKey]).fileSize, size <= maximumBytes,
              let bytes = try? Data(contentsOf: url) else { return nil }
        return decode(bytes)
    }

    #if os(iOS)
    public static let group = "group.com.dantopspin.boldshift"
    public static let widgetKind = "BoldShiftToday"
    public static func fileURL() -> URL? {
        FileManager.default.containerURL(forSecurityApplicationGroupIdentifier: group)?
            .appendingPathComponent("WidgetProgress", isDirectory: true)
            .appendingPathComponent("progress-v1.json")
    }
    #endif
}
