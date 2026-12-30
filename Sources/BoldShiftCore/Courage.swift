import Foundation

/// How nervous someone says they are, before and after a step. Optional, and never a score:
/// it is only ever compared with their own guess.
public enum Nerves: Int, Codable, CaseIterable, Comparable, Sendable {
    case calm, little, quite, very
    public static func < (a: Self, b: Self) -> Bool { a.rawValue < b.rawValue }
}

/// Day 1 and today, side by side, at the first camp.
public struct LookBack: Equatable, Sendable {
    public let first: Completion
    public let latest: Completion
    /// How nervous each one felt, only when the latest felt calmer: it never reads as a step back.
    public var calmer: (first: Nerves, latest: Nerves)? {
        guard let before = first.felt, let now = latest.felt, now < before else { return nil }
        return (before, now)
    }
}

/// One finished step where both questions were answered.
public struct NerveCheck: Equatable, Identifiable, Sendable {
    public enum Outcome: Equatable, Sendable { case better, asGuessed, harder }
    public let step: Int
    public let guess: Nerves
    public let felt: Nerves
    public var id: Int { step }
    public var outcome: Outcome { felt < guess ? .better : felt > guess ? .harder : .asGuessed }
    public init(step: Int, guess: Nerves, felt: Nerves) {
        self.step = step
        self.guess = guess
        self.felt = felt
    }
}

/// Courage outside the 60 steps. It adds a spark and never moves the climb along.
public struct BraveMoment: Codable, Equatable, Identifiable, Sendable {
    public enum Kind: String, Codable, CaseIterable, Sendable { case spokeUp, saidNo, askedForHelp, startedChat }
    public static let maximumBytes = 1_024
    public static let maximumCount = 2_000
    public let id: UUID
    public let path: Path
    public let day: Int
    public let kind: Kind?
    public let text: String

    var isValid: Bool {
        (-3_000_000...3_000_000).contains(day) && text.utf8.count <= Self.maximumBytes &&
        text == text.trimmingCharacters(in: .whitespacesAndNewlines) && (kind != nil || !text.isEmpty)
    }
}

/// The words someone chose for a camp they reached.
public struct CampFlag: Codable, Equatable, Sendable {
    public static let maximumLength = 40
    public let path: Path
    public let camp: Int
    public let words: String

    var isValid: Bool {
        (1...8).contains(camp) && !words.isEmpty && words.count <= Self.maximumLength && words.utf8.count <= 512 &&
        words == words.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    /// Lines short enough for a flag, taken from someone's own notes and never reworded.
    /// The last sentence of the newest note comes first: it's usually how the moment ended.
    public static func suggestions(from notes: [String]) -> [String] {
        var found: [String] = []
        for note in notes.reversed() {
            var sentences: [String] = []
            note.enumerateSubstrings(in: note.startIndex..., options: .bySentences) { sentence, _, _, _ in
                if let sentence { sentences.append(sentence) }
            }
            for sentence in sentences.reversed() {
                let line = sentence.trimmingCharacters(in: .whitespacesAndNewlines)
                if !line.isEmpty, line.count <= maximumLength, line.utf8.count <= 512, !line.contains(where: \.isNewline),
                   !found.contains(line) { found.append(line) }
            }
        }
        return found
    }
}

extension PathProgress {
    /// Steps with both answers, oldest first.
    public var nerveChecks: [NerveCheck] {
        completions.enumerated().compactMap { index, item in
            guard let guess = item.expected, let felt = item.felt else { return nil }
            return NerveCheck(step: index + 1, guess: guess, felt: felt)
        }
    }

    /// Their first step beside the latest one, once a whole camp lies between them.
    public var lookBack: LookBack? {
        guard completions.count >= 7, let first = completions.first, let latest = completions.last else { return nil }
        return LookBack(first: first, latest: latest)
    }

    /// Steps that felt easier than guessed.
    public var easierCount: Int { nerveChecks.count { $0.outcome == .better } }

    /// One true thing to say before the next step, from their own answers. Nil when there is none.
    public var encouragement: Encouragement? {
        let checks = nerveChecks
        guard let last = checks.last else { return nil }
        if checks.count >= 2, checks.suffix(2).allSatisfy({ $0.outcome == .better }) { return .lastTwoEasier }
        if easierCount >= 3 { return .easier(easierCount) }
        return switch last.outcome {
        case .better: .lastEasier
        case .harder: .hardAndDone
        case .asGuessed: nil
        }
    }
}

public enum Encouragement: Equatable, Sendable {
    case lastTwoEasier, easier(Int), lastEasier, hardAndDone
}

/// Explicitly logged moments and completed own challenges on one path.
public struct WeeklyPersonalActivity: Equatable, Sendable {
    public let moments: Int
    public let challenges: Int
}

extension Profile {
    public func weeklyPersonalActivity(path: Path, endingAt today: Int) -> WeeklyPersonalActivity {
        guard (-3_000_000...3_000_000).contains(today) else { return .init(moments: 0, challenges: 0) }
        let week = (today - 6)...today
        return .init(
            moments: braveMoments.filter { $0.path == path && week.contains($0.day) }.count,
            challenges: personalPractices.filter { item in
                item.path == path && (item.completedDay.map(week.contains) ?? false)
            }.count)
    }

    /// Days in a row, up to today or yesterday, with a step on any path or of a repeat plan, a challenge of their own or a brave moment.
    /// Zero after a gap. It is only ever shown as a quiet extra, never as something to lose.
    public func daysInARow(today: Int) -> Int {
        guard (-3_000_000...3_000_000).contains(today) else { return 0 }
        var days = Set(braveMoments.map(\.day) + personalPractices.filter(\.litSpark).compactMap(\.completedDay)
                       + repeatPlans.flatMap(\.doneDays))
        for path in Path.allCases { days.formUnion(progress(for: path).completions.map(\.dayOrdinal)) }
        var day = days.contains(today) ? today : today - 1
        var count = 0
        while days.contains(day) { count += 1; day -= 1 }
        return count
    }

    /// One for each step, each challenge of their own and each brave moment on the path.
    public func sparks(for path: Path) -> Int {
        progress(for: path).completedCount + braveMoments.count { $0.path == path }
            + personalPractices.count { $0.path == path && $0.litSpark }
    }

    public func campFlag(path: Path, camp: Int) -> CampFlag? {
        campFlags.first { $0.path == path && $0.camp == camp }
    }

    /// Notes written on the way to a camp, oldest first.
    public func campNotes(path: Path, camp: Int) -> [String] {
        guard (1...8).contains(camp) else { return [] }
        return progress(for: path).completions.dropFirst((camp - 1) * 7).prefix(7).compactMap(\.reflection)
    }
}
