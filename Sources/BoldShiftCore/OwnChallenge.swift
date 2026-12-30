import Foundation

/// Something they chose themselves, "Call the landlord" (DESIGN.md 31). It gets the same start and
/// finish as a step and lights a spark, but never moves the 60 steps, their dates or their awards.
/// Older files hold plain exercises here, without a kind and without a spark.
public struct PersonalPractice: Codable, Equatable, Identifiable, Sendable {
    public enum Kind: String, Codable, CaseIterable, Sendable { case call, message, question, decline, other }
    /// Done and waiting together, as for brave moments.
    public static let maximumCount = 2_000
    /// What the text field takes: these are the last words of a title.
    public static let maximumWords = 40

    public let id: UUID
    /// The climb its spark belongs to.
    public internal(set) var path: Path
    /// Their own words: "the landlord" for a call, the whole thing for `.other`.
    public let title: String
    public let createdDay: Int
    public internal(set) var completedDay: Int?
    public internal(set) var kind: Kind?
    /// Under way since; nil while it waits.
    public internal(set) var startedDay: Int?
    public internal(set) var expected: Nerves?
    public internal(set) var felt: Nerves?
    /// True once it was finished here. Exercises ticked off in older versions have no spark.
    var sparked: Bool?
    /// The exercise a friend asked them to do too; nil when they chose it themselves.
    public internal(set) var friendStepID: Int?

    public var isFromFriend: Bool { friendStepID != nil }
    public var isOpen: Bool { completedDay == nil }
    public var isUnderWay: Bool { isOpen && startedDay != nil }
    public var litSpark: Bool { sparked == true && !isOpen }
    public var outcome: NerveCheck.Outcome? {
        guard let expected, let felt else { return nil }
        return NerveCheck(step: 0, guess: expected, felt: felt).outcome
    }
    /// The same small pictures as the steps.
    public var scene: TaskScene {
        switch kind ?? .other {
        case .call: .call
        case .message: .message
        case .question: .ask
        case .decline: .decline
        case .other: .notice
        }
    }

    var isValid: Bool {
        let days = -3_000_000...3_000_000
        return !title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty && title.utf8.count <= 512 &&
            days.contains(createdDay) && (friendStepID.map { $0 > 0 } ?? true) &&
            (startedDay.map { $0 >= createdDay && days.contains($0) } ?? true) &&
            (completedDay.map { $0 >= (startedDay ?? createdDay) && days.contains($0) } ?? true)
    }
}

extension Profile {
    /// Waiting or under way: the one being done first, then the oldest.
    public var openChallenges: [PersonalPractice] {
        let open = personalPractices.filter(\.isOpen)
        return open.filter(\.isUnderWay) + open.filter { !$0.isUnderWay }
    }

    /// One of their own at a time is free. A friend's step never takes its place, and
    /// what's already here stays open to them either way.
    public func canAddChallenge(entitled: Bool) -> Bool { entitled || openChallenges.allSatisfy(\.isFromFriend) }
    /// One friend's step at a time is free, beside one of their own.
    public func canJoinFriend(entitled: Bool) -> Bool { entitled || !openChallenges.contains(where: \.isFromFriend) }

    public mutating func addOwnChallenge(kind: PersonalPractice.Kind, words: String, path: Path, today: Int,
                                         entitled: Bool, id: UUID = UUID()) throws {
        let item = PersonalPractice(id: id, path: path, title: words.split(whereSeparator: \.isWhitespace).joined(separator: " "),
                                    createdDay: today, kind: kind)
        guard item.isValid, !personalPractices.contains(where: { $0.id == id }) else { throw JourneyError.invalidPractice }
        guard canAddChallenge(entitled: entitled) else { throw JourneyError.locked }
        try add(item)
    }

    /// A step a friend asked them along for, beside the climb. It moves nothing on it.
    public mutating func joinFriend(_ step: Challenge, path: Path, today: Int, entitled: Bool, id: UUID = UUID()) throws {
        var item = PersonalPractice(id: id, path: path, title: step.title, createdDay: today, kind: .other)
        item.friendStepID = step.id
        guard item.isValid, !personalPractices.contains(where: { $0.id == id }),
              !openChallenges.contains(where: { $0.friendStepID == step.id }) else { throw JourneyError.invalidPractice }
        guard canJoinFriend(entitled: entitled) else { throw JourneyError.locked }
        try add(item)
    }

    private mutating func add(_ item: PersonalPractice) throws {
        guard personalPractices.count < PersonalPractice.maximumCount else { throw JourneyError.practiceLimit }
        personalPracticeRecords = personalPractices + [item]
    }

    public mutating func startOwnChallenge(id: UUID, today: Int) throws {
        try changeOwn(id) { item in
            guard today >= item.createdDay else { throw JourneyError.invalidDate }
            guard item.startedDay == nil else { return }
            item.startedDay = today
            item.expected = nil
        }
    }

    /// Given once, while it's under way.
    public mutating func guessOwnChallenge(id: UUID, _ guess: Nerves) throws {
        try changeOwn(id) { item in
            guard item.isUnderWay, item.expected == nil else { throw JourneyError.unavailable }
            item.expected = guess
        }
    }

    /// Back to waiting. Nothing is counted.
    public mutating func putBackOwnChallenge(id: UUID) throws {
        try changeOwn(id) { item in
            item.startedDay = nil
            item.expected = nil
        }
    }

    /// Its spark lights on the climb they're on now.
    public mutating func finishOwnChallenge(id: UUID, felt: Nerves?, path: Path, today: Int) throws {
        try changeOwn(id) { item in
            guard let started = item.startedDay else { throw JourneyError.invalidCompletion }
            guard today >= started else { throw JourneyError.invalidDate }
            item.completedDay = today
            item.felt = felt
            item.path = path
            item.sparked = true
        }
    }

    public mutating func removeOwnChallenge(id: UUID) throws {
        guard personalPractices.contains(where: { $0.id == id }) else { throw JourneyError.unavailable }
        personalPracticeRecords = personalPractices.filter { $0.id != id }
    }

    /// Only one that isn't done yet can change.
    private mutating func changeOwn(_ id: UUID, _ change: (inout PersonalPractice) throws -> Void) throws {
        var records = personalPractices
        guard let index = records.firstIndex(where: { $0.id == id && $0.isOpen }) else { throw JourneyError.unavailable }
        try change(&records[index])
        guard records[index].isValid else { throw JourneyError.invalidDate }
        personalPracticeRecords = records
    }
}

/// One true reason to come back for the next step.
public enum TomorrowReason: Equatable, Sendable {
    /// The last one of this kind felt easier than guessed.
    case easierKind(TaskScene)
    case general(Encouragement)
    /// Why Pip picked it.
    case picked(PickReason)
}

extension Curriculum {
    /// Both exercises of the next step, while it can still be chosen. Empty when there's nothing to choose.
    public func nextChoices(profile: Profile, path: Path) -> [Challenge] {
        guard otherExercise(profile: profile, path: path) != nil else { return [] }
        return candidates(path: path, day: profile.progress(for: path).completedCount + 1)
    }

    /// Whether to ask which of the two it should be. Not once they've chosen, and not on the days
    /// that follow from their first step: one suggestion, with the other one still on the step's page.
    public func asksForNext(profile: Profile, path: Path) -> Bool {
        nextChoices(profile: profile, path: path).count > 1 && !profile.pickedNext(for: path) &&
            followUp(profile: profile, path: path, day: profile.progress(for: path).completedCount + 1) == nil
    }

    /// The second of a step's two exercises has its own picture, so the pair never looks the same.
    public func isSecond(_ challenge: Challenge) -> Bool {
        // An interview, a meeting or a talk with someone happens at a table; meeting people doesn't.
        if let event = eventsByID[challenge.id] {
            return ![PracticeSituation.presentation.rawValue, PracticeSituation.conversation.rawValue].contains(event.situation)
        }
        return candidates(path: challenge.path, day: challenge.day).dropFirst().contains { $0.id == challenge.id }
    }

    public func reason(for next: Challenge, profile: Profile) -> TomorrowReason? {
        let progress = profile.progress(for: next.path)
        let last = progress.completions.last { item in
            // Only an explicitly interaction-oriented exercise is comparable to another interaction.
            // Private and preparatory variants never imply that a real chat or question took place.
            item.expected != nil && item.felt != nil &&
                practiceContext(for: item.challengeID, variant: item.variant) == .interaction &&
                practiceContext(for: next.id, variant: .standard) == .interaction &&
                exercise(path: next.path, id: item.challengeID)?.scene == next.scene
        }
        if let scene = next.scene, let last, let guess = last.expected, let felt = last.felt, felt < guess {
            return .easierKind(scene)
        }
        if let reason = pickReason(for: next, profile: profile) { return .picked(reason) }
        return progress.encouragement.map { .general($0) }
    }
}

extension Profile {
    /// They chose the step that's next themselves.
    public func pickedNext(for path: Path) -> Bool {
        pickedDays?[path.rawValue] == progress(for: path).completedCount + 1
    }

    /// Settles which of the next step's two exercises it will be.
    public mutating func pickNextExercise(path: Path, id: Int, curriculum: Curriculum) throws {
        try rememberNextExercise(path: path, id: id, curriculum: curriculum)
    }
}
