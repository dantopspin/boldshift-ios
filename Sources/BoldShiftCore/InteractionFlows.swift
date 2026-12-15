import Foundation

/// Only view-local setup values live here. The caller still owns the actual
/// durable creation/import operation. An introductory rehearsal is not a
/// journey completion. It may be skipped without a reward or penalty.
public struct OnboardingFlow: Equatable, Sendable {
    public enum Stage: Equatable, Sendable {
        case welcome, goal, situation, difficulty, introduction
        case readyToSave, saving(UUID), finished
    }
    public struct Selection: Equatable, Sendable {
        public let path: Path
        public let situation: PracticeSituation
        public let preference: StartingPreference
    }
    public private(set) var stage: Stage = .welcome
    private var activeIntroductionID: UUID?
    /// Capture at render time to reject a repeated navigation action after a transition.
    public private(set) var navigationToken = UUID()
    public private(set) var path: Path?
    public private(set) var situation: PracticeSituation?
    public private(set) var preference: StartingPreference?
    public init() {}
    public var selection: Selection? {
        guard let path, let situation, let preference else { return nil }
        return Selection(path: path, situation: situation, preference: preference)
    }
    public mutating func start(expected: UUID) throws {
        try checkNavigation(expected)
        guard stage == .welcome else { throw RehearsalError.unavailableAction }
        move(to: .goal)
    }
    private func checkNavigation(_ expected: UUID) throws {
        guard expected == navigationToken else { throw RehearsalError.staleAction }
    }
    private mutating func move(to next: Stage) {
        stage = next; navigationToken = UUID(); activeIntroductionID = nil
    }
    public mutating func choose(path: Path, expected: UUID) throws {
        try checkNavigation(expected)
        guard stage == .goal else { throw RehearsalError.unavailableAction }
        self.path = path
        navigationToken = UUID()
    }
    public mutating func choose(situation: PracticeSituation, expected: UUID) throws {
        try checkNavigation(expected)
        guard stage == .situation else { throw RehearsalError.unavailableAction }
        self.situation = situation
        navigationToken = UUID()
    }
    public mutating func choose(preference: StartingPreference, expected: UUID) throws {
        try checkNavigation(expected)
        guard stage == .difficulty else { throw RehearsalError.unavailableAction }
        self.preference = preference
        navigationToken = UUID()
    }
    public mutating func next(expected: UUID) throws {
        try checkNavigation(expected)
        switch stage {
        case .goal where path != nil: move(to: .situation)
        case .situation where situation != nil: move(to: .difficulty)
        case .difficulty where selection != nil: move(to: .introduction)
        default: throw RehearsalError.unavailableAction
        }
    }
    public mutating func back(expected: UUID) throws {
        try checkNavigation(expected)
        switch stage {
        case .goal: move(to: .welcome)
        case .situation: move(to: .goal)
        case .difficulty: move(to: .situation)
        case .introduction: move(to: .difficulty)
        case .readyToSave: move(to: .introduction)
        default: throw RehearsalError.unavailableAction
        }
    }
    public mutating func introduction(expected: UUID) throws -> RehearsalSession {
        try checkNavigation(expected)
        guard stage == .introduction, let path else { throw RehearsalError.unavailableAction }
        let session = RehearsalSession(script: try RehearsalLibrary.introduction(for: path))
        activeIntroductionID = session.id
        navigationToken = UUID()
        return session
    }
    public mutating func finishIntroduction(_ session: RehearsalSession, expected: UUID) throws {
        try checkNavigation(expected)
        guard stage == .introduction, let path, activeIntroductionID == session.id,
              session.script == (try RehearsalLibrary.introduction(for: path)),
              session.phase == .completed else { throw RehearsalError.unavailableAction }
        move(to: .readyToSave)
    }
    public mutating func skipIntroduction(expected: UUID) throws {
        try checkNavigation(expected)
        guard stage == .introduction else { throw RehearsalError.unavailableAction }
        move(to: .readyToSave)
    }
    public struct SaveRequest: Equatable, Sendable {
        public let id: UUID
        public let selection: Selection
    }
    public mutating func beginSave(expected: UUID) throws -> SaveRequest {
        try checkNavigation(expected)
        guard stage == .readyToSave, let selection else { throw RehearsalError.unavailableAction }
        let id = UUID()
        move(to: .saving(id))
        return SaveRequest(id: id, selection: selection)
    }
    @discardableResult
    public mutating func resolveSave(id: UUID, success: Bool) -> Bool {
        guard stage == .saving(id) else { return false }
        move(to: success ? .finished : .readyToSave)
        return true
    }
}

public enum JourneyNodePreview: Equatable, Sendable {
    case completed
    case current(JourneyAvailability)
    case ahead
}

/// Map focus is deliberately separate from completed progress. Exploring
/// future camps cannot unlock anything or start an exercise.
public struct MapExploration: Equatable, Sendable {
    public private(set) var path: Path
    private enum Focus: Equatable, Sendable { case following(Int), exploring(Int) }
    private var focus: Focus
    public var viewedCamp: Int {
        switch focus { case .following(let camp), .exploring(let camp): camp }
    }
    public init(progress: PathProgress) {
        path = progress.path; focus = .following(progress.currentCamp)
    }
    public mutating func reconcile(with progress: PathProgress) {
        if path != progress.path { self = MapExploration(progress: progress); return }
        switch focus {
        case .following: focus = .following(progress.currentCamp)
        case .exploring(let camp) where camp == progress.currentCamp: focus = .following(camp)
        case .exploring: break
        }
    }
    public mutating func viewCamp(_ number: Int, progress: PathProgress) throws {
        guard path == progress.path, progress.camps.contains(where: { $0.number == number })
        else { throw JourneyError.unavailable }
        focus = number == progress.currentCamp ? .following(number) : .exploring(number)
    }
    public func showsReturnToPip(progress: PathProgress) -> Bool {
        guard path == progress.path, case .exploring(let camp) = focus else { return false }
        return camp != progress.currentCamp
    }
    public mutating func returnToPip(progress: PathProgress) {
        self = MapExploration(progress: progress)
    }
    public func preview(step: Int, progress: PathProgress, today: Int, entitled: Bool) -> JourneyNodePreview? {
        guard path == progress.path, (1...60).contains(step) else { return nil }
        if step <= progress.completedCount { return .completed }
        if step == progress.completedCount + 1 { return .current(progress.availability(today: today, entitled: entitled)) }
        return .ahead
    }
}

/// A single owner for transient rehearsals. No content or progress is persisted.
/// An ordinary interruption preserves the draft in memory; a privacy lock,
/// reset or explicit dismissal discards it instead.
public struct RehearsalLifecycle: Equatable, Sendable {
    private enum State: Equatable, Sendable {
        case active(RehearsalSession), suspended(RehearsalSession), closed
    }
    private var state: State
    public init(script: RehearsalScript) { state = .active(RehearsalSession(script: script)) }
    public var session: RehearsalSession? {
        guard case .active(let session) = state else { return nil }
        return session
    }
    public var isSuspended: Bool {
        if case .suspended = state { return true }
        return false
    }
    public enum Action: Equatable, Sendable {
        case select(String), selectPart(String, String), submit, retry, next, end
    }
    public mutating func send(_ action: Action, expected: RehearsalSession.Token) throws {
        guard case .active(var session) = state else { throw RehearsalError.unavailableAction }
        switch action {
        case .select(let id): try session.select(id, expected: expected)
        case .selectPart(let part, let choice): try session.selectPart(part, choiceID: choice, expected: expected)
        case .submit: try session.submit(expected: expected)
        case .retry: try session.exploreAnotherResponse(expected: expected)
        case .next: try session.continueAfterFeedback(expected: expected)
        case .end: try session.end(expected: expected)
        }
        state = session.phase == .ended ? .closed : .active(session)
    }
    public mutating func suspend() {
        guard case .active(var session) = state else { return }
        session.invalidateActions()
        state = .suspended(session)
    }
    public mutating func resume() {
        guard case .suspended(var session) = state else { return }
        session.invalidateActions()
        state = .active(session)
    }
    public mutating func discard() { state = .closed }
}

/// Presentation-only handoff for a canonical journey step. This type cannot
/// mutate Profile or grant entitlements. The authoritative attempt/completion
/// is read from the latest store snapshot on every render/action.
public struct JourneyPracticeHandoff: Equatable, Sendable {
    public enum Phase: Equatable, Sendable {
        case unavailable
        case preview(JourneyAvailability)
        case inProgress(Attempt)
        case needsRestart(Attempt)
        case reflect(Completion)
    }
    public let path: Path
    public let challengeID: Int
    public let step: Int
    public init(challenge: Challenge) {
        path = challenge.path; challengeID = challenge.id; step = challenge.day
    }
    public func phase(profile: Profile, curriculum: Curriculum, today: Int, entitled: Bool) -> Phase {
        guard profile.selectedPath == path,
              curriculum.challenge(path: path, day: step)?.id == challengeID else { return .unavailable }
        let progress = profile.progress(for: path)
        if let completion = progress.completions.first(where: { $0.challengeID == challengeID }) {
            return .reflect(completion)
        }
        guard step == progress.completedCount + 1 else { return .unavailable }
        let availability = progress.availability(today: today, entitled: entitled)
        guard availability == .ready else { return .preview(availability) }
        if let attempt = progress.attempt, attempt.challengeID == challengeID {
            return attempt.dayOrdinal == today ? .inProgress(attempt) : .needsRestart(attempt)
        }
        return .preview(.ready)
    }
    /// Optional private preparation for the currently available step only.
    /// The returned session cannot initiate an attempt.
    public func preparation(profile: Profile, curriculum: Curriculum, today: Int, entitled: Bool) throws -> RehearsalScript {
        guard phase(profile: profile, curriculum: curriculum, today: today, entitled: entitled) == .preview(.ready),
              let challenge = curriculum.challenge(path: path, day: step),
              let alternative = challenge.text(for: .alternative) else { throw JourneyError.unavailable }
        return try RehearsalScript(id: "prepare." + path.rawValue + "." + String(challengeID),
            situation: RehearsalLibrary.defaultSituation(for: path), title: challenge.title,
            steps: [RehearsalStep(id: "private", prompt: alternative, format: .guidedPractice)])
    }
}

/// Calendar month recap derived from earned completion history in the
/// persisted home timezone. No targets, comparisons, or persistent flags.
public struct MonthlyRecap: Equatable, Sendable {
    public let completedSteps: Int
    public let activeDays: Int
    public let campsReached: Int
    public let firstDay: Int
    public let lastDay: Int

    public static func previousMonth(profile: Profile, now: Date) -> MonthlyRecap? {
        guard now.timeIntervalSinceReferenceDate.isFinite,
              let zone = TimeZone(identifier: profile.timezoneID),
              let policy = try? DayPolicy(timezoneID: profile.timezoneID) else { return nil }
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = zone
        guard let current = calendar.dateInterval(of: .month, for: now),
              let prior = calendar.date(byAdding: .month, value: -1, to: current.start),
              let first = try? policy.ordinal(at: prior),
              let boundary = try? policy.ordinal(at: current.start) else { return nil }
        let last = boundary - 1
        guard first <= last else { return nil }
        var steps = 0, camps = 0
        var days = Set<Int>()
        for path in Path.allCases {
            for (index, item) in profile.progress(for: path).completions.enumerated()
                where (first...last).contains(item.dayOrdinal) {
                steps += 1
                days.insert(item.dayOrdinal)
                if (index + 1) % 7 == 0 && index + 1 <= 56 { camps += 1 }
            }
        }
        guard steps > 0 else { return nil }
        return MonthlyRecap(completedSteps: steps, activeDays: days.count, campsReached: camps,
                            firstDay: first, lastDay: last)
    }
}
