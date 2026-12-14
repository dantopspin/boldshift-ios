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
    public private(set) var path: Path?
    public private(set) var situation: PracticeSituation?
    public private(set) var preference: StartingPreference?
    public init() {}
    public var selection: Selection? {
        guard let path, let situation, let preference else { return nil }
        return Selection(path: path, situation: situation, preference: preference)
    }
    public mutating func start() throws {
        guard stage == .welcome else { throw RehearsalError.unavailableAction }
        stage = .goal
    }
    public mutating func choose(path: Path) throws {
        guard stage == .goal else { throw RehearsalError.unavailableAction }
        self.path = path
    }
    public mutating func choose(situation: PracticeSituation) throws {
        guard stage == .situation else { throw RehearsalError.unavailableAction }
        self.situation = situation
    }
    public mutating func choose(preference: StartingPreference) throws {
        guard stage == .difficulty else { throw RehearsalError.unavailableAction }
        self.preference = preference
    }
    public mutating func next() throws {
        switch stage {
        case .goal where path != nil: stage = .situation
        case .situation where situation != nil: stage = .difficulty
        case .difficulty where selection != nil: stage = .introduction
        default: throw RehearsalError.unavailableAction
        }
    }
    public mutating func back() throws {
        switch stage {
        case .goal: stage = .welcome
        case .situation: stage = .goal
        case .difficulty: stage = .situation
        case .introduction: stage = .difficulty
        case .readyToSave: stage = .introduction
        default: throw RehearsalError.unavailableAction
        }
    }
    public func introduction(id: UUID = UUID()) throws -> RehearsalSession {
        guard stage == .introduction, let path else { throw RehearsalError.unavailableAction }
        return RehearsalSession(script: try RehearsalLibrary.introduction(for: path), id: id)
    }
    public mutating func finishIntroduction(_ session: RehearsalSession) throws {
        guard stage == .introduction, let path,
              session.script == (try RehearsalLibrary.introduction(for: path)),
              session.phase == .completed else { throw RehearsalError.unavailableAction }
        stage = .readyToSave
    }
    public mutating func skipIntroduction() throws {
        guard stage == .introduction else { throw RehearsalError.unavailableAction }
        stage = .readyToSave
    }
    public mutating func beginSave(id: UUID = UUID()) throws -> Selection {
        guard stage == .readyToSave, let selection else { throw RehearsalError.unavailableAction }
        stage = .saving(id)
        return selection
    }
    @discardableResult
    public mutating func resolveSave(id: UUID, success: Bool) -> Bool {
        guard stage == .saving(id) else { return false }
        stage = success ? .finished : .readyToSave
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
    public private(set) var viewedCamp: Int
    public init(progress: PathProgress) {
        path = progress.path; viewedCamp = progress.currentCamp
    }
    public mutating func reconcile(with progress: PathProgress) {
        if path != progress.path { self = MapExploration(progress: progress) }
    }
    public mutating func viewCamp(_ number: Int, progress: PathProgress) throws {
        guard path == progress.path, progress.camps.contains(where: { $0.number == number })
        else { throw JourneyError.unavailable }
        viewedCamp = number
    }
    public func showsReturnToPip(progress: PathProgress) -> Bool {
        path == progress.path && viewedCamp != progress.currentCamp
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
