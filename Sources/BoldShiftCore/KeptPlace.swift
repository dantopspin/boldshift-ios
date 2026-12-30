import Foundation

/// Where someone was and what they hadn't finished, for when iOS closes the app in the background.
/// It never holds progress: that is only ever saved by `ProgressStore`.
public struct KeptPlace: Codable, Equatable, Sendable {
    /// Setup up to where they stopped. Kept for a week, and gone once setup is saved.
    public struct Setup: Codable, Equatable, Sendable {
        /// Their answer to "is there a date?".
        public enum Start: String, Codable, Sendable { case event, first }
        public enum Day: Codable, Equatable, Sendable { case unsure, on(Int) }
        public var goal: PracticeSituation
        public var start: Start?
        public var day: Day?
        /// The line picked in the first lesson, by its place there.
        public var choice: Int?
        /// Their own first sentence for an event.
        public var line: String?
        /// The step a friend asked them along for.
        public var friendStep: Int?
        public fileprivate(set) var savedAt: Date

        public init(goal: PracticeSituation, start: Start? = nil, friendStep: Int? = nil, now: Date = .now) {
            self.goal = goal
            self.start = start
            self.friendStep = friendStep
            savedAt = now
        }
    }

    /// The tab they were on, and whether today's step was open.
    public struct Page: Codable, Equatable, Sendable {
        public let tab: String
        public let step: Bool
        let leftAt: Date
    }

    private struct Words: Codable, Equatable, Sendable {
        let key: String
        let text: String
    }

    /// Where unsaved words belong. A step's note has one key, wherever it's being written.
    public enum WordsKey: Equatable, Sendable {
        case note(Path, Int), moment, own(PersonalPractice.Kind)
        var name: String {
            switch self {
            case .note(let path, let id): "note-\(path.rawValue)-\(id)"
            case .moment: "moment"
            case .own(let kind): "own-\(kind.rawValue)"
            }
        }
    }

    public static let setupLife: TimeInterval = 7 * 86_400
    public static let pageLife: TimeInterval = 3_600
    public static let maximumWords = 12
    /// Twice what a note may be saved with, so a note that is still too long isn't lost either.
    public static let maximumWordsBytes = 32_768
    public static let maximumBytes = 1_048_576

    public private(set) var setup: Setup?
    /// The step they last asked a friend to do too, until they've told them how it went.
    public var askedStep: Int?
    private var page: Page?
    private var words: [Words] = []

    public init() {}

    /// Anything unreadable, too big or too old is simply not there.
    public static func read(_ data: Data?, now: Date = .now) -> Self {
        guard let data, data.count <= maximumBytes, var value = try? JSONDecoder().decode(Self.self, from: data),
              value.words.count <= maximumWords,
              value.words.allSatisfy({ $0.text.utf8.count <= maximumWordsBytes }),
              Set(value.words.map(\.key)).count == value.words.count else { return Self() }
        if let setup = value.setup, !isFresh(setup.savedAt, for: setupLife, now: now) { value.setup = nil }
        return value
    }

    private static func isFresh(_ date: Date, for life: TimeInterval, now: Date) -> Bool {
        (0..<life).contains(now.timeIntervalSince(date))
    }

    public mutating func startSetup(_ value: Setup?) { setup = value }

    /// Adds an answer to a setup that is under way; does nothing once it's finished.
    public mutating func updateSetup(now: Date = .now, _ change: (inout Setup) -> Void) {
        guard var value = setup else { return }
        change(&value)
        value.savedAt = now
        setup = value
    }

    public func words(for key: WordsKey) -> String? { words.first { $0.key == key.name }?.text }

    /// Remembers words that differ from what is `saved`; the same words need no second copy.
    public mutating func keep(_ text: String, for key: WordsKey, saved: String = "") {
        guard text != saved else { forget(key); return }
        guard text.utf8.count <= Self.maximumWordsBytes else { return }
        forget(key)
        words = words.suffix(Self.maximumWords - 1) + [Words(key: key.name, text: text)]
    }

    public mutating func forget(_ key: WordsKey) { words.removeAll { $0.key == key.name } }

    public mutating func leave(tab: String, step: Bool, now: Date = .now) {
        page = Page(tab: tab, step: step, leftAt: now)
    }

    /// The page to reopen, once. After an hour the app opens on Climb.
    public mutating func takePage(now: Date = .now) -> Page? {
        defer { page = nil }
        return page.flatMap { Self.isFresh($0.leftAt, for: Self.pageLife, now: now) ? $0 : nil }
    }
}
