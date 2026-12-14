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
