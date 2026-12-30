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

/// What kind of thing a step asks for. Each kind has one scene on the step's page.
public enum TaskScene: String, CaseIterable, Codable, Sendable { case notice, ask, talk, speak, decline, call, message }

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
    /// Words to use, on the steps written for a real event.
    public var say: String? = nil
    public var minutes: Int? = nil
    /// Which small picture opens the step. Steps for an event have none of their own: they're spoken.
    public var scene: TaskScene? = nil
    /// Its one main skill.
    public var skill: Skill? = nil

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

/// Step 1 for one answer to "What would you like to get easier?": a line to say right there,
/// then the exercises that follow from it on days 2 and 3.
public struct FirstStep: Decodable, Equatable, Sendable {
    public let situation: PracticeSituation
    public let step: Challenge
    /// Exercises already on the path, for steps 2 and 3.
    public let next: [Int]
    /// What they did, once it's done.
    public let did: String
    /// Why step 2 follows from it.
    public let because: String
}

public struct Curriculum: Decodable, Sendable {
    private let challenges: [String: [Challenge]]
    private let alternateChallenges: [String: [Challenge]]
    private let pathWeekNames: [String: [String: String]]?
    let eventClimbs: [String: EventClimb]?
    /// By exercise id.
    let lessons: [String: Lesson]?
    /// Authored context for each version, independent of its difficulty. Older catalogs omit this.
    let practiceContexts: [String: PracticeContexts]?
    /// In the order they're offered in setup. Older catalogs have none.
    public let firstSteps: [FirstStep]
    private let candidatesByDay: [Path: [Int: [Challenge]]]
    private let exercisesByID: [Path: [Int: Challenge]]
    struct IndexedEvent: Sendable {
        let path: Path
        let situation: String
        let step: EventClimb.Step
    }
    let eventsByID: [Int: IndexedEvent]
    public func campName(path: Path, number: Int) -> String? {
        pathWeekNames?[path.rawValue]?[String(number)]
    }
    public func contains(_ challenge: Challenge) -> Bool {
        if candidates(path: challenge.path, day: challenge.day).contains(challenge) { return true }
        if challenge.day == 1, firstStep(id: challenge.id)?.step == challenge { return true }
        // An event's step can take any place on its path, with their own opening line.
        return (1...60).contains(challenge.day) &&
            eventChallenge(id: challenge.id, path: challenge.path, day: challenge.day, line: challenge.say) == challenge
    }
    private enum CodingKeys: String, CodingKey { case challenges, alternateChallenges, pathWeekNames, eventClimbs, lessons, practiceContexts, firstSteps }
    public init(from decoder: any Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        let decoded = try container.decode([String: [Challenge]].self, forKey: .challenges)
        challenges = decoded.mapValues { $0.sorted { $0.day < $1.day } }
        let decodedAlternates = (try container.decodeIfPresent([String: [Challenge]].self, forKey: .alternateChallenges) ?? [:]).mapValues { $0.sorted { $0.day < $1.day } }
        alternateChallenges = decodedAlternates
        pathWeekNames = try container.decodeIfPresent([String: [String: String]].self, forKey: .pathWeekNames)
        let decodedEvents = try container.decodeIfPresent([String: EventClimb].self, forKey: .eventClimbs)
        eventClimbs = decodedEvents
        lessons = try container.decodeIfPresent([String: Lesson].self, forKey: .lessons)
        practiceContexts = try container.decodeIfPresent([String: PracticeContexts].self, forKey: .practiceContexts)
        firstSteps = try container.decodeIfPresent([FirstStep].self, forKey: .firstSteps) ?? []
        var slots: [Path: [Int: [Challenge]]] = [:]
        var ids: [Path: [Int: Challenge]] = [:]
        for path in Path.allCases {
            for challenge in (decoded[path.rawValue] ?? []) + (decodedAlternates[path.rawValue] ?? []) {
                slots[path, default: [:]][challenge.day, default: []].append(challenge)
                if ids[path, default: [:]][challenge.id] == nil {
                    ids[path, default: [:]][challenge.id] = challenge
                }
            }
        }
        candidatesByDay = slots
        exercisesByID = ids
        var events: [Int: IndexedEvent] = [:]
        for (situation, climb) in decodedEvents ?? [:] {
            for step in climb.all {
                events[step.id] = IndexedEvent(path: climb.path, situation: situation, step: step)
            }
        }
        eventsByID = events
    }
    public func ordered(_ path: Path) -> [Challenge] {
        challenges[path.rawValue] ?? []
    }
    public func challenge(path: Path, day: Int) -> Challenge? {
        let items = ordered(path)
        guard day > 0, day <= items.count else { return nil }
        return items[day - 1]
    }
    /// Two independently authored exercises for each journey slot; older catalogs can have one.
    public func candidates(path: Path, day: Int) -> [Challenge] {
        guard (1...60).contains(day), challenge(path: path, day: day) != nil else { return [] }
        return candidatesByDay[path]?[day] ?? []
    }

    /// Its text by id. Ask `PathProgress.step(of:)` for the place it took in someone's climb.
    public func exercise(path: Path, id: Int) -> Challenge? {
        exercisesByID[path]?[id] ?? firstStep(id: id).flatMap { $0.step.path == path ? $0.step : nil }
            ?? eventChallenge(id: id, path: path, day: 1, line: nil)
    }

    public func firstStep(for situation: PracticeSituation) -> FirstStep? { firstSteps.first { $0.situation == situation } }
    public func firstStep(id: Int) -> FirstStep? { firstSteps.first { $0.step.id == id } }

    /// The exercise that follows from the first step they took, on days 2 and 3.
    func followUp(profile: Profile, path: Path, day: Int) -> (first: FirstStep, challenge: Challenge)? {
        let progress = profile.progress(for: path)
        guard (2...3).contains(day), let id = progress.completions.first?.challengeID ?? progress.assignedChallengeID,
              let first = firstStep(id: id), first.next.indices.contains(day - 2),
              let challenge = candidates(path: path, day: day).first(where: { $0.id == first.next[day - 2] }) else { return nil }
        return (first, challenge)
    }

    /// The same, in its place in this person's climb and with their own opening line.
    private func placed(profile: Profile, path: Path, id: Int, day: Int) -> Challenge? {
        let situation = eventsByID[id]?.situation
        let line = ([profile.event].compactMap(\.self) + profile.earlierEvents.reversed()).first { $0.situation.rawValue == situation }?.line
        return eventChallenge(id: id, path: path, day: day, line: line) ?? exercise(path: path, id: id)
    }

    /// A stable choice from the bounded slot, not Swift's process-randomized hash.
    /// The seed is saved with the profile; difficulty remains an explicit variant choice.
    public func offered(path: Path, day: Int, seed: UInt64?) -> Challenge? {
        let options = candidates(path: path, day: day)
        guard let first = options.first else { return nil }
        guard let seed, options.count > 1 else { return first }
        let salt: UInt64 = switch path {
        case .social: 0xA0761D6478BD642F
        case .speaking: 0xE7037ED1A0B428DB
        case .assertiveness: 0x8EBC6AF09C88C6E3
        }
        var value = seed ^ salt ^ (UInt64(day) &* 0x9E3779B97F4A7C15)
        value = (value ^ (value >> 30)) &* 0xBF58476D1CE4E5B9
        value = (value ^ (value >> 27)) &* 0x94D049BB133111EB
        value ^= value >> 31
        return options[Int(value % UInt64(options.count))]
    }

    public func resolved(profile: Profile, path: Path, day: Int) -> Challenge? {
        guard (1...60).contains(day) else { return nil }
        let progress = profile.progress(for: path)
        if day <= progress.completedCount {
            return placed(profile: profile, path: path, id: progress.completions[day - 1].challengeID, day: day)
        }
        if day == progress.completedCount + 1,
           let id = progress.assignedChallengeID ?? progress.attempt?.challengeID {
            return placed(profile: profile, path: path, id: id, day: day)
        }
        if let plan = profile.event, plan.outcome == nil, plan.path == path, let step = eventStep(plan, at: day) { return step }
        // An explicit V5 choice was encoded relative to the original ranker, not the seed alone.
        // Keep using that base for remembered choices so a ranking upgrade cannot reverse them.
        if day == progress.completedCount + 1, profile.pickedNext(for: path) || profile.swappedDay(for: path) == day {
            let first = legacyPick(profile: profile, path: path, day: day)?.challenge
            guard profile.swappedDay(for: path) == day else { return first }
            return candidates(path: path, day: day).first { $0.id != first?.id } ?? first
        }
        return pick(profile: profile, path: path, day: day)?.challenge
    }

    /// The slot's second exercise, while the next step can still be changed: starting it settles the choice.
    public func otherExercise(profile: Profile, path: Path) -> Challenge? {
        let progress = profile.progress(for: path)
        guard progress.completedCount < 60, progress.assignedChallengeID == nil, progress.attempt == nil else { return nil }
        let day = progress.completedCount + 1
        guard let current = resolved(profile: profile, path: path, day: day) else { return nil }
        // An event's steps are chosen for it; there's no other one to offer.
        let options = candidates(path: path, day: day)
        guard options.contains(where: { $0.id == current.id }) else { return nil }
        return options.first { $0.id != current.id }
    }

    public func resolvedOrder(profile: Profile, path: Path) -> [Challenge] {
        (1...60).compactMap { resolved(profile: profile, path: path, day: $0) }
    }

    /// Unused exercises are available for extra private practice, not another XP award.
    public func unusedExercises(profile: Profile, path: Path) -> [Challenge] {
        let earned = Set(profile.progress(for: path).completions.map(\.challengeID))
        return (1...60).flatMap { candidates(path: path, day: $0) }.filter { !earned.contains($0.id) }
    }

    /// Validate historical identity, not current award values or difficulty copy.
    public func validateHistory(_ profile: Profile) throws {
        // A format-valid backup must also refer to the authored catalog. Never load a plan
        // that can open a blank step.
        for plan in profile.repeatPlans {
            guard let climb = eventClimbs?[plan.situation.rawValue],
                  Set(plan.stepIDs).isSubset(of: Set(climb.all.map(\.id))) else { throw JourneyError.invalidState }
        }
        for plan in profile.earlierEvents {
            guard let climb = eventClimbs?[plan.situation.rawValue], climb.path == plan.path,
                  Set(plan.challengeIDs).isSubset(of: Set(climb.all.map(\.id))) else { throw JourneyError.invalidState }
        }
        // A chosen line or version that no longer fits is ignored where it's read
        // (`chosenLine`, `plannedVariant`). It's a preference, never a reason to refuse someone's progress.
        if let plan = profile.event {
            guard plan.isValid, let climb = eventClimbs?[plan.situation.rawValue], climb.path == plan.path else {
                throw JourneyError.invalidState
            }
            let own = Set(climb.all.map(\.id))
            let progress = profile.progress(for: plan.path)
            let begun = progress.assignedChallengeID ?? progress.attempt?.challengeID
            // Rescheduling may put a new segment after an already-started ordinary
            // step. It may not create an unexplained gap or reoffer an earned ID.
            let latestFirstStep = progress.completedCount + 1 + (begun.map { own.contains($0) ? 0 : 1 } ?? 0)
            guard plan.firstStep <= latestFirstStep,
                  plan.challengeIDs.allSatisfy(own.contains) else { throw JourneyError.invalidState }
            for (offset, id) in plan.challengeIDs.enumerated() {
                let slot = plan.firstStep + offset
                if let earned = progress.completions.firstIndex(where: { $0.challengeID == id }) {
                    guard earned + 1 == slot else { throw JourneyError.invalidState }
                }
                if plan.outcome == nil, slot <= progress.completedCount {
                    guard progress.completions[slot - 1].challengeID == id else { throw JourneyError.invalidState }
                }
            }
        }
        for path in Path.allCases {
            let progress = profile.progress(for: path)
            for (index, completion) in progress.completions.enumerated() {
                guard slot(profile: profile, path: path, day: index + 1, holds: completion.challengeID, earned: true) else {
                    throw JourneyError.invalidState
                }
            }
            if let assigned = progress.assignedChallengeID {
                guard slot(profile: profile, path: path, day: progress.completedCount + 1, holds: assigned, earned: false) else {
                    throw JourneyError.invalidState
                }
            }
            if let attempt = progress.attempt {
                let day = progress.completedCount + 1
                guard slot(profile: profile, path: path, day: day, holds: attempt.challengeID, earned: false),
                      let expected = candidates(path: path, day: day).first(where: { $0.id == attempt.challengeID })
                        ?? exercise(path: path, id: attempt.challengeID),
                      progress.assignedChallengeID.map({ $0 == attempt.challengeID }) ?? true,
                      expected.supports(attempt.variant),
                      attempt.xp == (attempt.variant == .standard ? expected.baseXP : expected.baseXP / 2)
                    else { throw JourneyError.invalidState }
            }
        }
    }

    private func slot(profile: Profile, path: Path, day: Int, holds id: Int, earned: Bool) -> Bool {
        let plan = profile.event.flatMap { $0.path == path ? $0 : nil }
        if let plan, let planned = plan.challengeID(at: day), plan.outcome == nil { return id == planned }
        if candidates(path: path, day: day).contains(where: { $0.id == id }) { return true }
        if let first = firstStep(id: id) { return day == 1 && first.step.path == path }
        guard let plan, eventsByID[id]?.situation == plan.situation.rawValue else {
            // A finished event of another kind keeps its steps, before the current plan begins.
            return (plan.map { day < $0.firstStep || $0.outcome != nil } ?? true) &&
                profile.earlierEvents.contains { $0.path == path && $0.situation.rawValue == eventsByID[id]?.situation }
        }
        // Closed plans keep an already-begun event step. Earlier earned event
        // segments can precede the current segment after moving a date.
        return plan.challengeID(at: day) == id || (earned && day < plan.firstStep && !plan.challengeIDs.contains(id))
    }

    public static func load(_ data: Data) throws -> Self {
        let result = try JSONDecoder().decode(Self.self, from: data)
        var ids = Set<Int>()
        guard Set(result.challenges.keys) == Set(Path.allCases.map(\.rawValue)),
              result.alternateChallenges.isEmpty || Set(result.alternateChallenges.keys) == Set(Path.allCases.map(\.rawValue)) else {
            throw JourneyError.invalidState
        }
        for path in Path.allCases {
            let items = result.ordered(path)
            let alternatives = result.alternateChallenges[path.rawValue] ?? []
            guard items.map(\.day) == Array(1...60),
                  alternatives.isEmpty || alternatives.map(\.day) == Array(1...60) else { throw JourneyError.invalidState }
            for item in items + alternatives {
                guard item.path == path, item.id > 0, (0...1000).contains(item.baseXP),
                      !item.title.isEmpty, !item.description.isEmpty,
                      ids.insert(item.id).inserted else { throw JourneyError.invalidState }
            }
            for (primary, alternate) in zip(items, alternatives) {
                guard primary.baseXP == alternate.baseXP, primary.category == alternate.category,
                      primary.difficulty == alternate.difficulty, alternate.supports(.gentle),
                      alternate.supports(.alternative) else { throw JourneyError.invalidState }
            }
        }
        for (situation, climb) in result.eventClimbs ?? [:] {
            guard PracticeSituation(rawValue: situation) != nil, climb.isValid,
                  climb.all.allSatisfy({ ids.insert($0.id).inserted }) else { throw JourneyError.invalidState }
        }
        guard Set(result.firstSteps.map(\.situation)).count == result.firstSteps.count else { throw JourneyError.invalidState }
        for first in result.firstSteps {
            let step = first.step
            guard step.day == 1, step.id > 0, (0...1000).contains(step.baseXP), ids.insert(step.id).inserted,
                  step.supports(.gentle), step.supports(.alternative), step.skill != nil,
                  ![step.title, step.description, first.did, first.because].contains(where: \.isEmpty),
                  first.next.count == 2, result.lessons?[String(step.id)] != nil,
                  zip(2...3, first.next).allSatisfy({ day, id in result.candidates(path: step.path, day: day).contains { $0.id == id } })
            else { throw JourneyError.invalidState }
        }
        guard (result.lessons ?? [:]).allSatisfy({ key, lesson in Int(key).map(ids.contains) == true && lesson.isValid }) else {
            throw JourneyError.invalidState
        }
        if let contexts = result.practiceContexts {
            guard Set(contexts.keys) == Set(ids.map { String($0) }) else { throw JourneyError.invalidState }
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

    /// A representative local noon for a stored day, independent of the
    /// device's current calendar or timezone. Reject nonexistent civil days.
    public func date(for ordinal: Int) throws -> Date {
        guard (-3_000_000...3_000_000).contains(ordinal),
              let zone = TimeZone(identifier: timezoneID) else { throw JourneyError.invalidDate }
        var utc = Calendar(identifier: .gregorian)
        utc.timeZone = .gmt
        guard let midnight = utc.date(byAdding: .day, value: ordinal, to: Date(timeIntervalSince1970: 0)) else {
            throw JourneyError.invalidDate
        }
        let parts = utc.dateComponents([.year, .month, .day], from: midnight)
        var local = Calendar(identifier: .gregorian)
        local.timeZone = zone
        guard let result = local.date(from: DateComponents(year: parts.year, month: parts.month, day: parts.day, hour: 12)),
              try self.ordinal(at: result) == ordinal else { throw JourneyError.invalidDate }
        return result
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
    public var photoID: UUID? = nil
    /// How nervous they expected to be, asked before starting. Absent in older files or when skipped.
    public private(set) var expected: Nerves? = nil
    /// How nervous they really were.
    public fileprivate(set) var felt: Nerves? = nil

    /// Their rating, or with none, the answer they gave to "How nervous were you?".
    var wentFine: Bool { rating.map { $0 != .hard } ?? (felt.map { $0 <= .little } ?? false) }

    init(challengeID: Int, dayOrdinal: Int, variant: Variant, xp: Int, rating: DifficultyRating?, expected: Nerves? = nil) {
        self.challengeID = challengeID
        self.dayOrdinal = dayOrdinal
        self.variant = variant
        self.xp = xp
        self.rating = rating
        self.expected = expected
    }
}

public struct Attempt: Codable, Equatable, Sendable {
    public let challengeID: Int
    public let variant: Variant
    public let dayOrdinal: Int
    public let xp: Int
    /// Optional guess, "How nervous are you?". Absent in older files.
    public var expected: Nerves? = nil
    /// A fresh identity for each explicit start, even within the same civil day.
    public var activityID: UUID? = nil

    public func activityKey(path: Path) -> String {
        activityID?.uuidString ?? "\(path.rawValue)-\(challengeID)-\(dayOrdinal)"
    }
}

/// Read-only counts from completed steps in a rolling seven-day window.
/// Ratings are optional observations; a missing rating is never a low score.
public struct WeeklyRecap: Equatable, Sendable {
    public private(set) var standardCount = 0
    public private(set) var gentleCount = 0
    public private(set) var privateCount = 0
    public private(set) var easyCount = 0
    public private(set) var rightCount = 0
    public private(set) var hardCount = 0
    public private(set) var lessNervousCount = 0
    public private(set) var asNervousCount = 0
    public private(set) var moreNervousCount = 0

    /// Both questions must have been answered on the same completed step.
    public var pairedNervesCount: Int { lessNervousCount + asNervousCount + moreNervousCount }
    public var completedCount: Int { standardCount + gentleCount + privateCount }
    public var ratedCount: Int { easyCount + rightCount + hardCount }

    fileprivate init(completions: [Completion]) {
        for completion in completions {
            switch completion.variant {
            case .standard: standardCount += 1
            case .gentle: gentleCount += 1
            case .alternative: privateCount += 1
            }
            switch completion.rating {
            case .easy: easyCount += 1
            case .right: rightCount += 1
            case .hard: hardCount += 1
            case nil: break
            }
            if let expected = completion.expected, let felt = completion.felt {
                if felt < expected { lessNervousCount += 1 }
                else if felt == expected { asNervousCount += 1 }
                else { moreNervousCount += 1 }
            }
        }
    }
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
    public private(set) var assignedChallengeID: Int?
    public init(path: Path = .social) { self.path = path }
    public var completedCount: Int { completions.count }
    /// The place a finished step took in this climb, or nil if it isn't finished.
    public func step(of challengeID: Int) -> Int? {
        completions.firstIndex { $0.challengeID == challengeID }.map { $0 + 1 }
    }
    public var currentCamp: Int { min(completedCount / 7 + 1, 9) }
    public var camps: [JourneyCamp] {
        (1...9).map { number in
            let first = (number - 1) * 7 + 1
            let last = min(number * 7, 60)
            return JourneyCamp(number: number, firstStep: first, lastStep: last,
                               completedSteps: max(0, min(completedCount, last) - first + 1))
        }
    }
    public var reachedSummit: Bool { completedCount == 60 }
    public func availability(today: Int, entitled: Bool) -> JourneyAvailability {
        if reachedSummit { return .summit }
        if let last = completions.last {
            if today < last.dayOrdinal { return .clockBehind }
            if today == last.dayOrdinal { return .completeToday }
        }
        return completedCount >= 7 && !entitled ? .locked : .ready
    }
    /// One step a day, but for the second: it may share the first one's day (`Profile.hasOneMore`).
    private func follows(_ today: Int) -> Bool {
        guard let last = completions.last else { return true }
        return today > last.dayOrdinal || (completedCount == 1 && today == last.dayOrdinal)
    }
    public func pipState(today: Int) -> PipState {
        if reachedSummit { return .summit }
        guard let last = completions.last else { return .firstStep }
        if today == last.dayOrdinal { return .completed }
        if (-3_000_000...3_000_000).contains(today), today - last.dayOrdinal > 1 { return .returning }
        return .ready
    }
    public var pipScale: Double { 1 + Double(completedCount) / 60 * 0.46 }

    /// Rolling seven local days, not a streak or a target. Future records are
    /// excluded if the clock is behind the most recent completion.
    public func weeklyRecap(endingAt today: Int) -> WeeklyRecap {
        guard (-3_000_000...3_000_000).contains(today) else { return WeeklyRecap(completions: []) }
        return WeeklyRecap(completions: completions.filter { (today - 6...today).contains($0.dayOrdinal) })
    }
    public func recommendation(today: Int, preference: StartingPreference) -> Variant {
        suggestion(today: today, preference: preference).variant
    }
    /// The version to suggest and why, so the screen can say it. The first match wins,
    /// and it only ever suggests: every version stays one tap away.
    public func suggestion(today: Int, preference: StartingPreference) -> VersionSuggestion {
        let validDay = (-3_000_000...3_000_000).contains(today)
        let history = validDay ? completions.filter { $0.dayOrdinal <= today } : completions
        // An unfinished, explicitly chosen version is not evidence of difficulty.
        if validDay, let attempt, attempt.dayOrdinal <= today {
            return VersionSuggestion(variant: attempt.variant, reason: .continuingChoice)
        }
        let returning = validDay && (history.last.map { today - $0.dayOrdinal > 1 } ?? false)
        let lastTwo = history.suffix(2)
        // Private practice must not automatically escalate to real-world practice
        // because of a break, anxiety, a hard rating, or the two-minute preference.
        if history.last?.variant == .alternative {
            if returning { return VersionSuggestion(variant: .alternative, reason: .returningPrivate) }
            if lastTwo.count == 2 && lastTwo.allSatisfy({ $0.variant == .alternative && $0.wentFine }) {
                return VersionSuggestion(variant: .gentle, reason: .privateGoingWell)
            }
            return VersionSuggestion(variant: .alternative, reason: .stayingPrivate)
        }
        if returning { return VersionSuggestion(variant: .gentle, reason: .returning) }
        // "Very nervous" on the last step, with no rating to say otherwise.
        if let last = history.last, last.rating == nil, last.felt == .very {
            return VersionSuggestion(variant: .gentle, reason: .feltNervous)
        }
        let recent = history.suffix(3).compactMap(\.rating)
        if recent.last == .hard {
            return VersionSuggestion(variant: .gentle, reason: history.last?.rating == .hard ? .feltHard : .recentHard)
        }
        // The two-minute preference is a lasting default, even after easy steps.
        if preference == .gentle { return VersionSuggestion(variant: .gentle, reason: .dailyTime) }
        if lastTwo.count == 2 && lastTwo.allSatisfy({ $0.variant != .alternative && $0.rating == .easy }) {
            return VersionSuggestion(variant: .standard, reason: .feltEasy)
        }
        if lastTwo.count == 2 && lastTwo.allSatisfy({ $0.variant == .gentle && $0.wentFine }) {
            return VersionSuggestion(variant: .standard, reason: .gentleGoingWell)
        }
        if history.last?.variant == .gentle { return VersionSuggestion(variant: .gentle, reason: .stayingGentle) }
        return VersionSuggestion(variant: .standard, reason: .usual)
    }
    public mutating func begin(_ challenge: Challenge, variant: Variant, today: Int, entitled: Bool, oneMore: Bool = false, expected: Nerves? = nil,
                               activityID: UUID = UUID()) throws {
        guard completedCount < 60 else { throw JourneyError.finished }
        guard entitled || completedCount < 7 else { throw JourneyError.locked }
        guard (-3_000_000...3_000_000).contains(today), challenge.path == path,
              challenge.id > 0, (0...1000).contains(challenge.baseXP), challenge.day == completedCount + 1,
              !completions.contains(where: { $0.challengeID == challenge.id }) else { throw JourneyError.unavailable }
        guard completions.last?.dayOrdinal != today || oneMore, follows(today) else { throw JourneyError.alreadyCompletedToday }
        guard challenge.supports(variant) else { throw JourneyError.missingVariant }
        guard (assignedChallengeID ?? attempt?.challengeID).map({ $0 == challenge.id }) ?? true else { throw JourneyError.unavailable }
        // A repeated start action cannot replace the original guess or activity
        // identity. A different version requires explicitly stopping first.
        if let current = attempt, current.dayOrdinal == today {
            guard current.challengeID == challenge.id, current.variant == variant else { throw JourneyError.unavailable }
            return
        }
        let earned = variant == .standard ? challenge.baseXP : challenge.baseXP / 2
        assignedChallengeID = challenge.id
        attempt = Attempt(challengeID: challenge.id, variant: variant, dayOrdinal: today, xp: earned,
                          expected: expected, activityID: activityID)
    }
    /// The guess, asked right after starting. It's given once and can't change afterwards.
    public mutating func recordGuess(challengeID: Int, _ guess: Nerves) throws {
        guard let current = attempt, current.challengeID == challengeID, current.expected == nil else { throw JourneyError.unavailable }
        attempt?.expected = guess
    }
    public mutating func deferAttempt() {
        if assignedChallengeID == nil { assignedChallengeID = attempt?.challengeID }
        attempt = nil
    }
    @discardableResult
    public mutating func complete(_ challenge: Challenge, today: Int, entitled: Bool) throws -> Bool {
        guard challenge.path == path else { throw JourneyError.unavailable }
        if completions.contains(where: { $0.challengeID == challenge.id }) { return false }
        guard entitled || completedCount < 7 else { throw JourneyError.locked }
        guard (-3_000_000...3_000_000).contains(today), completedCount < 60, challenge.day == completedCount + 1,
              let a = attempt, a.challengeID == challenge.id, a.dayOrdinal == today,
              challenge.supports(a.variant) else { throw JourneyError.invalidCompletion }
        // An attempt from the first day was only let in by `begin`.
        guard follows(today) else { throw JourneyError.alreadyCompletedToday }
        completions.append(Completion(challengeID: challenge.id, dayOrdinal: today, variant: a.variant, xp: a.xp, rating: nil, expected: a.expected))
        attempt = nil
        assignedChallengeID = nil
        return true
    }
    public mutating func rate(challengeID: Int, rating: DifficultyRating) throws {
        guard let index = completions.firstIndex(where: { $0.challengeID == challengeID }) else { throw JourneyError.unavailable }
        completions[index].rating = rating
    }
    public mutating func recordNerves(challengeID: Int, felt: Nerves) throws {
        guard let index = completions.firstIndex(where: { $0.challengeID == challengeID }) else { throw JourneyError.unavailable }
        completions[index].felt = felt
    }
    public mutating func reflect(challengeID: Int, note: String, mood: ReflectionMood? = nil) throws {
        guard let index = completions.firstIndex(where: { $0.challengeID == challengeID }) else { throw JourneyError.unavailable }
        let clean = note.trimmingCharacters(in: .whitespacesAndNewlines)
        guard clean.utf8.count <= 16_384 else { throw JourneyError.reflectionTooLong }
        completions[index].reflection = clean.isEmpty ? nil : clean
        completions[index].mood = mood
    }
    /// Attach a memory to an earned completion; photos are staged by ProgressStore.
    public mutating func attachPhoto(challengeID: Int, photoID: UUID) throws {
        guard let index = completions.firstIndex(where: { $0.challengeID == challengeID }),
              completions[index].photoID == nil else { throw JourneyError.unavailable }
        completions[index].photoID = photoID
    }

    func validateTransition(from previous: PathProgress) throws {
        guard path == previous.path, completedCount >= previous.completedCount,
              zip(previous.completions, completions).allSatisfy({ pair in
                  let (old, new) = pair
                  return old.challengeID == new.challengeID && old.dayOrdinal == new.dayOrdinal &&
                         old.variant == new.variant && old.xp == new.xp && old.expected == new.expected &&
                         (old.photoID.map { $0 == new.photoID } ?? true)
              }) else { throw JourneyError.invalidState }
        // Starting or deferring commits this slot's identity. Only completing it
        // can release that assignment, including legacy attempts without a stored ID.
        if let assigned = previous.assignedChallengeID ?? previous.attempt?.challengeID {
            if completedCount == previous.completedCount {
                guard (assignedChallengeID ?? attempt?.challengeID) == assigned else { throw JourneyError.invalidState }
            } else {
                guard completions[previous.completedCount].challengeID == assigned else { throw JourneyError.invalidState }
            }
        }
    }

    /// Restore-only attachment remapping. Ordinary mutations cannot replace earned photo references.
    mutating func remapPhotosForRestore(_ mapping: [UUID: UUID]) {
        for index in completions.indices {
            if let old = completions[index].photoID, let replacement = mapping[old] {
                completions[index].photoID = replacement
            }
        }
    }

    func validate() throws {
        guard completions.count <= 60,
              assignedChallengeID.map({ id in completedCount < 60 && id > 0 &&
                  !completions.contains(where: { $0.challengeID == id }) &&
                  (attempt.map { $0.challengeID == id } ?? true) }) ?? true, Set(completions.map(\.challengeID)).count == completions.count,
              completions.allSatisfy({ $0.challengeID > 0 && (0...1000).contains($0.xp) && (-3_000_000...3_000_000).contains($0.dayOrdinal) && ($0.reflection?.utf8.count ?? 0) <= 16_384 }),
              zip(completions, completions.dropFirst()).enumerated().allSatisfy({ index, pair in
                  pair.0.dayOrdinal < pair.1.dayOrdinal || (index == 0 && pair.0.dayOrdinal == pair.1.dayOrdinal)
              }),
              attempt.map({ a in completions.count < 60 && a.challengeID > 0 && (0...1000).contains(a.xp) && (-3_000_000...3_000_000).contains(a.dayOrdinal) && !completions.contains(where: { $0.challengeID == a.challengeID }) && follows(a.dayOrdinal) }) ?? true
        else { throw JourneyError.invalidState }
    }
}

public struct VersionSuggestion: Equatable, Sendable {
    public enum Reason: Equatable, Sendable {
        case returning, returningPrivate, continuingChoice, feltHard, feltNervous, recentHard, feltEasy, dailyTime, gentleGoingWell, stayingGentle, stayingPrivate, privateGoingWell, usual
    }
    public let variant: Variant
    public let reason: Reason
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

/// What someone chose to say about themselves on You. Every part is optional.
public struct Person: Codable, Equatable, Sendable {
    public static let maximumName = 40, maximumGoal = 60
    public internal(set) var name: String?
    /// "What I'm climbing for", in their own words.
    public internal(set) var goal: String?
    public internal(set) var photoID: UUID?

    /// "For speaking up in meetings", or their words alone when "for" wouldn't fit in front of them.
    public var goalNeedsFor: Bool {
        guard let goal else { return false }
        let start = goal.lowercased().replacingOccurrences(of: "\u{2019}", with: "'")
        return !["i ", "i'", "to ", "for ", "because ", "so "].contains { start.hasPrefix($0) }
    }

    public init(name: String = "", goal: String = "", photoID: UUID? = nil) {
        func clean(_ text: String) -> String? {
            let line = text.split(whereSeparator: \.isWhitespace).joined(separator: " ")
            return line.isEmpty ? nil : line
        }
        self.name = clean(name)
        self.goal = clean(goal)
        self.photoID = photoID
    }
    public var isEmpty: Bool { name == nil && goal == nil && photoID == nil }
    var isValid: Bool {
        (name.map { !$0.isEmpty && $0.count <= Self.maximumName && $0.utf8.count <= 512 } ?? true) &&
        (goal.map { !$0.isEmpty && $0.count <= Self.maximumGoal && $0.utf8.count <= 1024 } ?? true)
    }
}

public struct Profile: Codable, Equatable, Sendable {
    public let timezoneID: String
    public var selectedPath: Path
    public var preference: StartingPreference
    public var preferredSituation: PracticeSituation?
    public private(set) var exerciseSeed: UInt64?
    public private(set) var paths: [Path: PathProgress]
    /// The one step per path where the user asked for the other exercise. Absent in older files.
    private var swappedDays: [String: Int]?
    /// After Pro ends with all three paths begun: the two they keep. Absent otherwise.
    var keptPaths: [Path]?
    /// The one step per path they chose themselves the day before. Absent in older files.
    var pickedDays: [String: Int]?
    /// The climb towards a real event. Absent in older files and on the everyday climb.
    public internal(set) var event: EventPlan?
    /// Earlier events of another kind with steps on a climb. Absent in older files.
    var earlierEventRecords: [EventPlan]?
    public var earlierEvents: [EventPlan] { earlierEventRecords ?? [] }
    /// Events' steps done a second time. Absent in older files.
    var repeatPlanRecords: [RepeatPlan]?
    /// The line taken from each lesson, by exercise. Absent in older files.
    var chosenLines: [String: Int]?
    /// The version chosen before "Start later". It's shown first when they come back to that step.
    var plannedVersion: PlannedVersion?
    struct PlannedVersion: Codable, Equatable, Sendable { let challengeID: Int; let variant: Variant }
    public func plannedVariant(for challenge: Challenge) -> Variant? {
        plannedVersion.flatMap { $0.challengeID == challenge.id && challenge.supports($0.variant) ? $0.variant : nil }
    }
    var personalPracticeRecords: [PersonalPractice]?
    private var skillCheckInRecords: [SkillCheckIn]?
    private var braveMomentRecords: [BraveMoment]?
    private var campFlagRecords: [CampFlag]?
    /// Absent in older files and until they add something.
    private var personRecord: Person?
    public var person: Person { personRecord ?? Person() }
    public mutating func setPerson(_ person: Person) throws {
        guard person.isValid else { throw JourneyError.invalidState }
        personRecord = person.isEmpty ? nil : person
    }
    /// The first day any step was finished, on any path.
    public var firstStepDay: Int? { Path.allCases.compactMap { progress(for: $0).completions.first?.dayOrdinal }.min() }
    public var braveMoments: [BraveMoment] { braveMomentRecords ?? [] }
    public var campFlags: [CampFlag] { campFlagRecords ?? [] }
    public var personalPractices: [PersonalPractice] { personalPracticeRecords ?? [] }
    public var skillCheckIns: [SkillCheckIn] { skillCheckInRecords ?? [] }

    public mutating func addBraveMoment(path: Path, kind: BraveMoment.Kind?, text: String, today: Int, id: UUID = UUID()) throws {
        let moment = BraveMoment(id: id, path: path, day: today, kind: kind,
                                 text: text.trimmingCharacters(in: .whitespacesAndNewlines))
        guard moment.isValid, !braveMoments.contains(where: { $0.id == id }) else { throw JourneyError.invalidPractice }
        guard braveMoments.count < BraveMoment.maximumCount else { throw JourneyError.practiceLimit }
        braveMomentRecords = braveMoments + [moment]
    }
    public mutating func removeBraveMoment(id: UUID) throws {
        guard braveMoments.contains(where: { $0.id == id }) else { throw JourneyError.unavailable }
        braveMomentRecords = braveMoments.filter { $0.id != id }
    }
    /// Plants or changes the flag at a camp that has been reached.
    public mutating func plantFlag(path: Path, camp: Int, words: String) throws {
        let flag = CampFlag(path: path, camp: camp, words: words.trimmingCharacters(in: .whitespacesAndNewlines))
        guard flag.isValid, progress(for: path).completedCount >= camp * 7 else { throw JourneyError.unavailable }
        campFlagRecords = campFlags.filter { $0.path != path || $0.camp != camp } + [flag]
    }

    public mutating func removeFlag(path: Path, camp: Int) throws {
        guard campFlag(path: path, camp: camp) != nil else { throw JourneyError.unavailable }
        campFlagRecords = campFlags.filter { $0.path != path || $0.camp != camp }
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
    public init(timezoneID: String, selectedPath: Path, preference: StartingPreference, preferredSituation: PracticeSituation? = nil, exerciseSeed: UInt64? = nil) throws {
        _ = try DayPolicy(timezoneID: timezoneID)
        self.timezoneID = timezoneID
        self.selectedPath = selectedPath
        self.preference = preference
        self.preferredSituation = preferredSituation
        self.exerciseSeed = exerciseSeed
        self.paths = Dictionary(uniqueKeysWithValues: Path.allCases.map { ($0, PathProgress(path: $0)) })
    }
    /// First launch without a date: the answer, the line they took and the first step go into one profile,
    /// so there is one write and no half-finished state. "Later" keeps the step and its version waiting.
    public static func startingFirstStep(timezoneID: String, exerciseSeed: UInt64?, situation: PracticeSituation,
                                         line: Int?, variant: Variant, done: Bool, felt: Nerves? = nil,
                                         curriculum: Curriculum, now: Date) throws -> Profile {
        guard let step = curriculum.firstStep(for: situation)?.step else { throw JourneyError.unavailable }
        var profile = try Profile(timezoneID: timezoneID, selectedPath: step.path, preference: .standard,
                                  preferredSituation: situation, exerciseSeed: exerciseSeed)
        let today = try DayPolicy(timezoneID: timezoneID).ordinal(at: now)
        try profile.mutate(step.path) {
            try $0.begin(step, variant: variant, today: today, entitled: false)
            guard done else { $0.deferAttempt(); return }
            try $0.complete(step, today: today, entitled: false)
            if let felt { try $0.recordNerves(challengeID: step.id, felt: felt) }
        }
        if !done { profile.plannedVersion = PlannedVersion(challengeID: step.id, variant: variant) }
        if let line { try profile.chooseLine(line, for: step, curriculum: curriculum) }
        try curriculum.validateHistory(profile)
        return profile
    }

    /// The first day only: whoever has just done their first step may do the second right away, so
    /// there's something to try on the day they arrive. A plan for an event keeps its one step a day.
    /// Once that second step is begun it stays open, whatever else changes that day.
    public func hasOneMore(on path: Path, today: Int) -> Bool {
        let progress = progress(for: path)
        guard progress.completedCount == 1, progress.completions.last?.dayOrdinal == today else { return false }
        if progress.attempt?.dayOrdinal == today { return true }
        return Path.allCases.allSatisfy { $0 == path || self.progress(for: $0).completedCount == 0 }
            && (event?.path != path || eventPhase(today: today) == nil)
    }
    /// What the next step on a path is waiting for, with the first day's extra step counted in.
    public func availability(on path: Path, today: Int, entitled: Bool) -> JourneyAvailability {
        hasOneMore(on: path, today: today) ? .ready : progress(for: path).availability(today: today, entitled: entitled)
    }

    public mutating func enableExerciseVariety(seed: UInt64) {
        if exerciseSeed == nil { exerciseSeed = seed }
    }
    public func swappedDay(for path: Path) -> Int? { swappedDays?[path.rawValue] }
    /// Switches the next step to its other exercise, or back. Refused once the step has been started.
    public mutating func swapNextExercise(path: Path, curriculum: Curriculum) throws {
        guard let other = curriculum.otherExercise(profile: self, path: path) else { throw JourneyError.unavailable }
        try rememberNextExercise(path: path, id: other.id, curriculum: curriculum)
    }

    /// Encode a choice against the frozen V5 ordering, even if the new ranker suggested something else.
    /// This retains the existing save fields and works after a preference change or relaunch.
    mutating func rememberNextExercise(path: Path, id: Int, curriculum: Curriculum) throws {
        let day = progress(for: path).completedCount + 1
        guard curriculum.nextChoices(profile: self, path: path).contains(where: { $0.id == id }),
              let original = curriculum.legacyPick(profile: self, path: path, day: day)?.challenge
        else { throw JourneyError.unavailable }
        var days = swappedDays ?? [:]
        days[path.rawValue] = original.id == id ? nil : day
        swappedDays = days.isEmpty ? nil : days
        var picked = pickedDays ?? [:]
        picked[path.rawValue] = day
        pickedDays = picked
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
        guard timezoneID == previous.timezoneID, previous.exerciseSeed.map({ $0 == exerciseSeed }) ?? true else { throw JourneyError.invalidState }
        for path in Path.allCases {
            try progress(for: path).validateTransition(from: previous.progress(for: path))
        }
        // A saved run is append-only outside explicit archive restore/reset.
        guard repeatPlans.count >= previous.repeatPlans.count else { throw JourneyError.invalidState }
        for (old, new) in zip(previous.repeatPlans, repeatPlans) {
            guard old.id == new.id, old.situation == new.situation, old.createdDay == new.createdDay,
                  old.eventDay == new.eventDay, old.stepIDs == new.stepIDs, old.programLength == new.programLength,
                  new.doneDays.starts(with: old.doneDays),
                  old.stoppedDay.map({ new.stoppedDay == $0 && new.doneDays == old.doneDays }) ?? true
            else { throw JourneyError.invalidState }
        }
    }

    public var photoIDs: [UUID] {
        Path.allCases.flatMap { progress(for: $0).completions.compactMap(\.photoID) } + [person.photoID].compactMap(\.self)
    }

    /// Used only after explicit restore to avoid overwriting a different local attachment.
    func remappingPhotosForRestore(_ mapping: [UUID: UUID]) throws -> Profile {
        var result = self
        for path in Path.allCases { result.paths[path]?.remapPhotosForRestore(mapping) }
        if let id = person.photoID, let moved = mapping[id] { result.personRecord?.photoID = moved }
        try result.validate()
        return result
    }

    func validate() throws {
        _ = try DayPolicy(timezoneID: timezoneID)
        guard Set(paths.keys) == Set(Path.allCases), Set(photoIDs).count == photoIDs.count,
              personalPractices.count <= PersonalPractice.maximumCount, Set(personalPractices.map(\.id)).count == personalPractices.count,
              personalPractices.allSatisfy(\.isValid), skillCheckIns.count <= 600, Set(skillCheckIns.map(\.id)).count == skillCheckIns.count,
              skillCheckIns.allSatisfy({ (-3_000_000...3_000_000).contains($0.day) }),
              (swappedDays ?? [:]).allSatisfy({ Path(rawValue: $0.key) != nil && (1...60).contains($0.value) }),
              (pickedDays ?? [:]).allSatisfy({ Path(rawValue: $0.key) != nil && (1...60).contains($0.value) }),
              event?.isValid ?? true, person.isValid,
              earlierEvents.count <= 60, earlierEvents.allSatisfy({ $0.isValid && $0.outcome != nil }),
              repeatPlans.count <= RepeatPlan.maximumCount, repeatPlans.allSatisfy(\.isValid),
              Set(repeatPlans.map(\.id)).count == repeatPlans.count,
              plannedVersion.map({ $0.challengeID > 0 }) ?? true,
              (chosenLines ?? [:]).count <= 500, (chosenLines ?? [:]).allSatisfy({ Int($0.key).map { $0 > 0 } == true && (0..<3).contains($0.value) }),
              keptPaths.map({ $0.count == Profile.freePathLimit && Set($0).count == $0.count }) ?? true
        else { throw JourneyError.invalidState }
        guard braveMoments.count <= BraveMoment.maximumCount, braveMoments.allSatisfy(\.isValid),
              Set(braveMoments.map(\.id)).count == braveMoments.count,
              campFlags.allSatisfy({ $0.isValid && progress(for: $0.path).completedCount >= $0.camp * 7 }),
              Set(campFlags.map { "\($0.path.rawValue)-\($0.camp)" }).count == campFlags.count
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
