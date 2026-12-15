import Foundation

public enum Path: String, CaseIterable, Codable, Sendable {
    case social = "introvert", speaking, assertiveness
}
public enum Variant: String, Codable, Sendable { case standard, gentle, alternative }
public enum DifficultyRating: String, Codable, Sendable { case easy, right, hard }
public enum ReflectionMood: String, CaseIterable, Codable, Sendable { case positive, calm, mixed, difficult }
public enum PracticeSituation: String, CaseIterable, Codable, Sendable {
    case conversation, group, call, presentation, boundary, interview
}
public enum StartingPreference: String, CaseIterable, Codable, Sendable { case gentle, standard, stretch }

public enum JourneyError: Error, Equatable, Sendable {
    case invalidTimezone, invalidDate, unavailable, alreadyCompletedToday
    case finished, invalidCompletion, invalidState, unsupportedVersion
    case locked, missingVariant, reflectionTooLong, invalidPractice, practiceLimit, checkInTooSoon
}

public struct Challenge: Codable, Equatable, Sendable {
    public let id: Int
    public let day: Int
    public let title: String
    public let description: String
    public let difficulty: String
    public let baseXP: Int
    public let category: String
    public let proTip: String
    public let path: Path
    public let gentle: String?
    public let alternative: String?
    
    public func text(for variant: Variant) -> String? {
        switch variant {
        case .standard: description
        case .gentle: gentle.flatMap { $0.isEmpty ? nil : $0 }
        case .alternative: alternative.flatMap { $0.isEmpty ? nil : $0 }
        }
    }

    public func supports(_ variant: Variant) -> Bool {
        switch variant {
        case .standard: true
        case .gentle: gentle?.isEmpty == false
        case .alternative: alternative?.isEmpty == false
        }
    }
}

public struct Curriculum: Decodable, Sendable {
    private let challenges: [String: [Challenge]]
    private let pathWeekNames: [String: [String: String]]?
    public func campName(path: Path, number: Int) -> String? {
        pathWeekNames?[path.rawValue]?[String(number)]
    }
    public func contains(_ challenge: Challenge) -> Bool {
        ordered(challenge.path).contains(challenge)
    }
    private enum CodingKeys: String, CodingKey { case challenges, pathWeekNames }
    public init(from decoder: any Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        let decoded = try container.decode([String: [Challenge]].self, forKey: .challenges)
        challenges = decoded.mapValues { $0.sorted { $0.day < $1.day } }
        pathWeekNames = try container.decodeIfPresent([String: [String: String]].self, forKey: .pathWeekNames)
    }
    public func ordered(_ path: Path) -> [Challenge] {
        challenges[path.rawValue] ?? []
    }
    public func challenge(path: Path, day: Int) -> Challenge? {
        let items = ordered(path)
        guard day > 0, day <= items.count else { return nil }
        return items[day - 1]
    }
    /// Validate historical identity, not current award values or difficulty copy:
    /// content can be revised without rewriting a user's earned history.
    public func validateHistory(_ profile: Profile) throws {
        for path in Path.allCases {
            let expected = ordered(path)
            let progress = profile.progress(for: path)
            guard progress.completions.map(\.challengeID) == Array(expected.prefix(progress.completedCount)).map(\.id)
                else { throw JourneyError.invalidState }
            if let attempt = progress.attempt {
                guard expected.indices.contains(progress.completedCount),
                      expected[progress.completedCount].id == attempt.challengeID,
                      expected[progress.completedCount].supports(attempt.variant),
                      attempt.xp == (attempt.variant == .standard ? expected[progress.completedCount].baseXP : expected[progress.completedCount].baseXP / 2)
                    else { throw JourneyError.invalidState }
            }
        }
    }

    public static func load(_ data: Data) throws -> Self {
        let result = try JSONDecoder().decode(Self.self, from: data)
        var ids = Set<Int>()
        for path in Path.allCases {
            let items = result.ordered(path)
            guard items.map(\.day) == Array(1...60) else { throw JourneyError.invalidState }
            for item in items {
                guard item.path == path, item.id > 0, (0...1000).contains(item.baseXP),
                      !item.title.isEmpty, !item.description.isEmpty,
                      ids.insert(item.id).inserted else { throw JourneyError.invalidState }
            }
        }
        return result
    }
}

/// Calendar-day ordinal in a persisted home timezone; DST does not change adjacency.
public struct DayPolicy: Sendable {
    public let timezoneID: String
    public init(timezoneID: String) throws {
        guard TimeZone(identifier: timezoneID) != nil else { throw JourneyError.invalidTimezone }
        self.timezoneID = timezoneID
    }
    public func ordinal(at date: Date) throws -> Int {
        guard date.timeIntervalSinceReferenceDate.isFinite else { throw JourneyError.invalidDate }
        guard let zone = TimeZone(identifier: timezoneID) else { throw JourneyError.invalidTimezone }
        var local = Calendar(identifier: .gregorian)
        local.timeZone = zone
        var utc = Calendar(identifier: .gregorian)
        utc.timeZone = .gmt
        let parts = local.dateComponents([.year, .month, .day], from: date)
        guard let midnight = utc.date(from: parts),
              let n = utc.dateComponents([.day], from: Date(timeIntervalSince1970: 0), to: midnight).day
        else { throw JourneyError.invalidDate }
        guard (-3_000_000...3_000_000).contains(n) else { throw JourneyError.invalidDate }
        return n
    }
}

public struct Completion: Codable, Equatable, Sendable {
    public let challengeID: Int
    public let dayOrdinal: Int
    public let variant: Variant
    public let xp: Int
    public var rating: DifficultyRating?
    public var reflection: String? = nil
    public var mood: ReflectionMood? = nil
}

public struct Attempt: Codable, Equatable, Sendable {
    public let challengeID: Int
    public let variant: Variant
    public let dayOrdinal: Int
    public let xp: Int
}

/// A calendar day in the persisted home timezone. Never implies a missed day is a failure.
public struct PracticeDay: Equatable, Identifiable, Sendable {
    public let ordinal: Int
    public let completed: Bool
    public var id: Int { ordinal }
}

public struct JourneyCamp: Identifiable, Equatable, Sendable {
    public let number: Int
    public let firstStep: Int
    public let lastStep: Int
    public let completedSteps: Int
    public var id: Int { number }
    public var isSummit: Bool { number == 9 }
    public var reached: Bool { completedSteps == lastStep - firstStep + 1 }
}

public enum JourneyAvailability: Equatable, Sendable {
    case summit, completeToday, clockBehind, locked, ready
}

public enum PipState: Equatable, Sendable {
    case firstStep, ready, returning, completed, summit
}

/// Presentation state is derived, never persisted as an extra source of truth.
public struct PathProgress: Codable, Equatable, Sendable {
    public let path: Path
    public private(set) var completions: [Completion] = []
    public private(set) var attempt: Attempt?
    public init(path: Path = .social) { self.path = path }
    public var completedCount: Int { completions.count }
    public var currentCamp: Int { min(completedCount / 7 + 1, 9) }
    /// A bounded window around the next stop; all markers correspond to real steps.
    public var trailSteps: [Int] {
        let next = min(completedCount + 1, 60)
        let first = max(1, min(next - 2, 54))
        return Array(first...min(first + 6, 60))
    }
    public var camps: [JourneyCamp] {
        (1...9).map { number in
            let first = (number - 1) * 7 + 1
            let last = min(number * 7, 60)
            return JourneyCamp(number: number, firstStep: first, lastStep: last,
                               completedSteps: max(0, min(completedCount, last) - first + 1))
        }
    }
    public var reachedHalfway: Bool { completedCount >= 30 }
    public var reachedSummit: Bool { completedCount == 60 }
    public func availability(today: Int, entitled: Bool) -> JourneyAvailability {
        if reachedSummit { return .summit }
        if let last = completions.last {
            if today < last.dayOrdinal { return .clockBehind }
            if today == last.dayOrdinal { return .completeToday }
        }
        return completedCount >= 7 && !entitled ? .locked : .ready
    }
    public func pipState(today: Int) -> PipState {
        if reachedSummit { return .summit }
        guard let last = completions.last else { return .firstStep }
        if today == last.dayOrdinal { return .completed }
        if (-3_000_000...3_000_000).contains(today), today - last.dayOrdinal > 1 { return .returning }
        return .ready
    }
    public var pipScale: Double { 1 + Double(completedCount) / 60 * 0.46 }

    /// Four rolling weeks ending today, based on real completion records rather than streak estimates.
    public func recentActivity(endingAt today: Int) -> [PracticeDay] {
        guard (-2_999_973...3_000_000).contains(today) else { return [] }
        let completedDays = Set(completions.map(\.dayOrdinal))
        return (today - 27...today).map {
            PracticeDay(ordinal: $0, completed: completedDays.contains($0))
        }
    }
    public var xp: Int { completions.reduce(0) { $0 + $1.xp } }
    public var longestStreak: Int {
        var best = 0, run = 0
        var previous: Int?
        for item in completions {
            run = previous.map { item.dayOrdinal - $0 == 1 } == true ? run + 1 : 1
            best = max(best, run)
            previous = item.dayOrdinal
        }
        return best
    }
    public func currentStreak(today: Int) -> Int {
        guard (-3_000_000...3_000_000).contains(today), let last = completions.last, today >= last.dayOrdinal,
              today - last.dayOrdinal <= 1 else { return 0 }
        var count = 1
        for i in completions.indices.reversed().dropLast() {
            if completions[i].dayOrdinal - completions[i-1].dayOrdinal != 1 { break }
            count += 1
        }
        return count
    }
    public func recommendation(today: Int, preference: StartingPreference) -> Variant {
        if (-3_000_000...3_000_000).contains(today), let last = completions.last, today - last.dayOrdinal > 1 { return .gentle }
        let recent = completions.suffix(3).compactMap(\.rating)
        if recent.last == .hard { return .gentle }
        if recent.count >= 2 && recent.suffix(2).allSatisfy({ $0 == .easy }) { return .standard }
        if completions.last?.variant == .gentle { return .gentle }
        // Daily time is a lasting default (You › Daily time), not only the first step's.
        return preference == .gentle ? .gentle : .standard
    }
    public mutating func begin(_ challenge: Challenge, variant: Variant, today: Int, entitled: Bool) throws {
        guard completedCount < 60 else { throw JourneyError.finished }
        guard entitled || completedCount < 7 else { throw JourneyError.locked }
        guard (-3_000_000...3_000_000).contains(today), challenge.path == path,
              challenge.id > 0, (0...1000).contains(challenge.baseXP), challenge.day == completedCount + 1,
              !completions.contains(where: { $0.challengeID == challenge.id }) else { throw JourneyError.unavailable }
        guard completions.last.map({ today > $0.dayOrdinal }) ?? true else { throw JourneyError.alreadyCompletedToday }
        guard challenge.supports(variant) else { throw JourneyError.missingVariant }
        let earned = variant == .standard ? challenge.baseXP : challenge.baseXP / 2
        attempt = Attempt(challengeID: challenge.id, variant: variant, dayOrdinal: today, xp: earned)
    }
    public mutating func deferAttempt() { attempt = nil }
    @discardableResult
    public mutating func complete(_ challenge: Challenge, today: Int, entitled: Bool) throws -> Bool {
        guard challenge.path == path else { throw JourneyError.unavailable }
        if completions.contains(where: { $0.challengeID == challenge.id }) { return false }
        guard entitled || completedCount < 7 else { throw JourneyError.locked }
        guard (-3_000_000...3_000_000).contains(today), completedCount < 60, challenge.day == completedCount + 1,
              let a = attempt, a.challengeID == challenge.id, a.dayOrdinal == today,
              challenge.supports(a.variant) else { throw JourneyError.invalidCompletion }
        guard completions.last.map({ today > $0.dayOrdinal }) ?? true else { throw JourneyError.alreadyCompletedToday }
        completions.append(Completion(challengeID: challenge.id, dayOrdinal: today, variant: a.variant, xp: a.xp, rating: nil))
        attempt = nil
        return true
    }
    public mutating func rate(challengeID: Int, rating: DifficultyRating) throws {
        guard let index = completions.firstIndex(where: { $0.challengeID == challengeID }) else { throw JourneyError.unavailable }
        completions[index].rating = rating
    }
    public mutating func reflect(challengeID: Int, note: String, mood: ReflectionMood? = nil) throws {
        guard let index = completions.firstIndex(where: { $0.challengeID == challengeID }) else { throw JourneyError.unavailable }
        let clean = note.trimmingCharacters(in: .whitespacesAndNewlines)
        guard clean.utf8.count <= 16_384 else { throw JourneyError.reflectionTooLong }
        completions[index].reflection = clean.isEmpty ? nil : clean
        completions[index].mood = mood
    }
    func validateTransition(from previous: PathProgress) throws {
        guard path == previous.path, completedCount >= previous.completedCount,
              zip(previous.completions, completions).allSatisfy({ pair in
                  let (old, new) = pair
                  return old.challengeID == new.challengeID && old.dayOrdinal == new.dayOrdinal &&
                         old.variant == new.variant && old.xp == new.xp
              }) else { throw JourneyError.invalidState }
    }

    func validate() throws {
        guard completions.count <= 60, Set(completions.map(\.challengeID)).count == completions.count,
              completions.allSatisfy({ $0.challengeID > 0 && (0...1000).contains($0.xp) && (-3_000_000...3_000_000).contains($0.dayOrdinal) && ($0.reflection?.utf8.count ?? 0) <= 16_384 }),
              zip(completions, completions.dropFirst()).allSatisfy({ $0.0.dayOrdinal < $0.1.dayOrdinal }),
              attempt.map({ a in completions.count < 60 && a.challengeID > 0 && (0...1000).contains(a.xp) && (-3_000_000...3_000_000).contains(a.dayOrdinal) && !completions.contains(where: { $0.challengeID == a.challengeID }) && (completions.last.map { a.dayOrdinal > $0.dayOrdinal } ?? true) }) ?? true
        else { throw JourneyError.invalidState }
    }
}

/// Optional exercises do not alter journey completion, XP, or streaks.
public struct PersonalPractice: Codable, Equatable, Identifiable, Sendable {
    public let id: UUID
    public let path: Path
    public let title: String
    public let createdDay: Int
    public var completedDay: Int?
}

/// Self-reported ease of a specific skill; not a clinical measure or a score.
public enum SkillEase: String, Codable, CaseIterable, Sendable {
    case difficult, manageable, comfortable
}
public struct SkillCheckIn: Codable, Equatable, Identifiable, Sendable {
    public let id: UUID
    public let path: Path
    public let day: Int
    public let ease: SkillEase
}

public struct Profile: Codable, Equatable, Sendable {
    public let timezoneID: String
    public var selectedPath: Path
    public var preference: StartingPreference
    public var preferredSituation: PracticeSituation?
    public private(set) var paths: [Path: PathProgress]
    private var personalPracticeRecords: [PersonalPractice]?
    private var skillCheckInRecords: [SkillCheckIn]?
    public var personalPractices: [PersonalPractice] { personalPracticeRecords ?? [] }
    public var skillCheckIns: [SkillCheckIn] { skillCheckInRecords ?? [] }

    public mutating func addPersonalPractice(path: Path, title: String, today: Int, id: UUID = UUID()) throws {
        let clean = title.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !clean.isEmpty, clean.utf8.count <= 512, (-3_000_000...3_000_000).contains(today),
              !personalPractices.contains(where: { $0.id == id }) else { throw JourneyError.invalidPractice }
        guard personalPractices.count < 100 else { throw JourneyError.practiceLimit }
        personalPracticeRecords = personalPractices + [
            PersonalPractice(id: id, path: path, title: clean, createdDay: today, completedDay: nil)
        ]
    }
    @discardableResult
    public mutating func completePersonalPractice(id: UUID, today: Int) throws -> Bool {
        var records = personalPractices
        guard let index = records.firstIndex(where: { $0.id == id }) else { throw JourneyError.unavailable }
        guard records[index].completedDay == nil else { return false }
        guard today >= records[index].createdDay, (-3_000_000...3_000_000).contains(today) else {
            throw JourneyError.invalidDate
        }
        records[index].completedDay = today
        personalPracticeRecords = records
        return true
    }
    public mutating func removePersonalPractice(id: UUID) throws {
        guard personalPractices.contains(where: { $0.id == id }) else { throw JourneyError.unavailable }
        personalPracticeRecords = personalPractices.filter { $0.id != id }
    }

    public mutating func recordSkillCheckIn(path: Path, ease: SkillEase, today: Int, id: UUID = UUID()) throws {
        guard (-3_000_000...3_000_000).contains(today) else { throw JourneyError.invalidDate }
        var records = skillCheckIns
        if let latest = records.filter({ $0.path == path }).max(by: { $0.day < $1.day }) {
            if latest.day == today {
                guard let index = records.firstIndex(where: { $0.id == latest.id }) else { throw JourneyError.invalidState }
                records[index] = SkillCheckIn(id: latest.id, path: path, day: today, ease: ease)
                skillCheckInRecords = records
                return
            }
            guard today - latest.day >= 7 else { throw JourneyError.checkInTooSoon }
        }
        guard records.count < 600, !records.contains(where: { $0.id == id }) else { throw JourneyError.practiceLimit }
        records.append(SkillCheckIn(id: id, path: path, day: today, ease: ease))
        skillCheckInRecords = records
    }
    public mutating func removeSkillCheckIn(id: UUID) throws {
        guard skillCheckIns.contains(where: { $0.id == id }) else { throw JourneyError.unavailable }
        skillCheckInRecords = skillCheckIns.filter { $0.id != id }
    }
    public init(timezoneID: String, selectedPath: Path, preference: StartingPreference, preferredSituation: PracticeSituation? = nil) throws {
        _ = try DayPolicy(timezoneID: timezoneID)
        self.timezoneID = timezoneID
        self.selectedPath = selectedPath
        self.preference = preference
        self.preferredSituation = preferredSituation
        self.paths = Dictionary(uniqueKeysWithValues: Path.allCases.map { ($0, PathProgress(path: $0)) })
    }
    public func progress(for path: Path) -> PathProgress { paths[path] ?? PathProgress(path: path) }
    public mutating func mutate(_ path: Path, _ action: (inout PathProgress) throws -> Void) throws {
        let previous = progress(for: path)
        var next = previous
        try action(&next)
        // This mutation API is not a reset/restore API. Existing completed
        // identity, dates, version and awards must remain immutable.
        guard next.path == path else { throw JourneyError.invalidState }
        try next.validateTransition(from: previous)
        try next.validate()
        paths[path] = next
    }
    func validateTransition(from previous: Profile) throws {
        guard timezoneID == previous.timezoneID else { throw JourneyError.invalidState }
        for path in Path.allCases {
            try progress(for: path).validateTransition(from: previous.progress(for: path))
        }
    }

    func validate() throws {
        _ = try DayPolicy(timezoneID: timezoneID)
        guard Set(paths.keys) == Set(Path.allCases),
              personalPractices.count <= 100, Set(personalPractices.map(\.id)).count == personalPractices.count,
              personalPractices.allSatisfy({ item in
                  !item.title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty &&
                  item.title.utf8.count <= 512 && (-3_000_000...3_000_000).contains(item.createdDay) &&
                  (item.completedDay.map { $0 >= item.createdDay && (-3_000_000...3_000_000).contains($0) } ?? true)
              }), skillCheckIns.count <= 600, Set(skillCheckIns.map(\.id)).count == skillCheckIns.count,
              skillCheckIns.allSatisfy({ (-3_000_000...3_000_000).contains($0.day) })
        else { throw JourneyError.invalidState }
        for path in Path.allCases {
            let days = skillCheckIns.filter { $0.path == path }.map(\.day).sorted()
            guard zip(days, days.dropFirst()).allSatisfy({ $0.1 - $0.0 >= 7 }) else {
                throw JourneyError.invalidState
            }
        }
        for (path, progress) in paths {
            guard path == progress.path else { throw JourneyError.invalidState }
            try progress.validate()
        }
    }
}
