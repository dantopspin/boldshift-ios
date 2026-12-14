import Foundation

public enum RehearsalError: Error, Equatable, Sendable {
    case invalidScript, staleAction, unavailableAction, invalidChoice
}

/// Text and stable IDs are separate. A future locale overlay must not change IDs.
public struct RehearsalChoice: Equatable, Sendable, Identifiable {
    public let id: String
    public let text: String
    public let perspective: String
    public init(id: String, text: String, perspective: String) {
        self.id = id; self.text = text; self.perspective = perspective
    }
}

public enum RehearsalFormat: Equatable, Sendable {
    case responseSelection([RehearsalChoice])
    case dialogue([RehearsalChoice])
    case guidedPractice
    public var choices: [RehearsalChoice] {
        switch self {
        case .responseSelection(let choices), .dialogue(let choices): choices
        case .guidedPractice: []
        }
    }
}

public struct RehearsalStep: Equatable, Sendable, Identifiable {
    public let id: String
    public let prompt: String
    public let format: RehearsalFormat
    public init(id: String, prompt: String, format: RehearsalFormat) {
        self.id = id; self.prompt = prompt; self.format = format
    }
}

public struct RehearsalScript: Equatable, Sendable, Identifiable {
    public let id: String
    public let situation: PracticeSituation
    public let title: String
    public let steps: [RehearsalStep]
    public init(id: String, situation: PracticeSituation, title: String, steps: [RehearsalStep]) throws {
        func valid(_ text: String, max: Int = 4096) -> Bool {
            !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty && text.utf8.count <= max
        }
        guard valid(id, max: 128), valid(title), (1...12).contains(steps.count),
              Set(steps.map(\.id)).count == steps.count else { throw RehearsalError.invalidScript }
        for step in steps {
            guard valid(step.id, max: 128), valid(step.prompt) else { throw RehearsalError.invalidScript }
            switch step.format {
            case .guidedPractice: break
            case .responseSelection(let choices), .dialogue(let choices):
                guard (2...4).contains(choices.count), Set(choices.map(\.id)).count == choices.count,
                      choices.allSatisfy({ valid($0.id, max: 128) && valid($0.text) && valid($0.perspective) })
                else { throw RehearsalError.invalidScript }
            }
        }
        self.id = id; self.situation = situation; self.title = title; self.steps = steps
    }
}

public enum PipExpression: Equatable, Sendable {
    case welcoming, curious, listening, encouraging, celebrating, resting
}

public extension PipState {
    var expression: PipExpression {
        switch self {
        case .firstStep, .returning: .welcoming
        case .ready: .encouraging
        case .completed, .summit: .celebrating
        }
    }
}

/// A transient value state machine. It has no persistence, score, XP,
/// entitlement, networking, microphone, or Profile mutation capability.
public struct RehearsalSession: Equatable, Sendable {
    public enum Phase: Equatable, Sendable {
        case responding(index: Int, selectedID: String?)
        case feedback(index: Int, choiceID: String)
        case completed
        case ended
    }
    public struct Token: Equatable, Sendable {
        fileprivate let sessionID: UUID
        fileprivate let revision: UInt64
    }
    public let id: UUID
    public let script: RehearsalScript
    public private(set) var phase: Phase = .responding(index: 0, selectedID: nil)
    private var revision: UInt64 = 0
    public init(script: RehearsalScript, id: UUID = UUID()) {
        self.id = id; self.script = script
    }
    public var token: Token { Token(sessionID: id, revision: revision) }
    public var currentStep: RehearsalStep? {
        switch phase {
        case .responding(let index, _), .feedback(let index, _): script.steps[index]
        case .completed, .ended: nil
        }
    }
    public var completedParts: Int {
        switch phase {
        case .responding(let index, _), .feedback(let index, _): index
        case .completed: script.steps.count
        case .ended: 0
        }
    }
    public var selectedChoice: RehearsalChoice? {
        guard let currentStep else { return nil }
        let id: String?
        switch phase {
        case .responding(_, let selection): id = selection
        case .feedback(_, let choice): id = choice
        default: id = nil
        }
        return currentStep.format.choices.first { $0.id == id }
    }
    public var perspective: String? {
        guard case .feedback = phase else { return nil }
        return selectedChoice?.perspective
    }
    public var expression: PipExpression {
        switch phase {
        case .responding: currentStep?.format == .guidedPractice ? .listening : .curious
        case .feedback: .encouraging
        case .completed: .celebrating
        case .ended: .resting
        }
    }
    public var canSubmit: Bool {
        guard case .responding(_, let selected) = phase, let currentStep else { return false }
        return currentStep.format == .guidedPractice || selected != nil
    }
    private func check(_ expected: Token) throws {
        guard expected == token else { throw RehearsalError.staleAction }
        guard revision < UInt64.max else { throw RehearsalError.unavailableAction }
    }
    private mutating func transition(to next: Phase) {
        phase = next; revision += 1
    }
    public mutating func select(_ choiceID: String, expected: Token) throws {
        try check(expected)
        guard case .responding(let index, _) = phase else { throw RehearsalError.unavailableAction }
        guard script.steps[index].format.choices.contains(where: { $0.id == choiceID })
        else { throw RehearsalError.invalidChoice }
        transition(to: .responding(index: index, selectedID: choiceID))
    }
    public mutating func submit(expected: Token) throws {
        try check(expected)
        guard case .responding(let index, let selected) = phase, canSubmit
        else { throw RehearsalError.unavailableAction }
        if let selected { transition(to: .feedback(index: index, choiceID: selected)) }
        else { advance(after: index) }
    }
    public mutating func exploreAnotherResponse(expected: Token) throws {
        try check(expected)
        guard case .feedback(let index, _) = phase else { throw RehearsalError.unavailableAction }
        transition(to: .responding(index: index, selectedID: nil))
    }
    public mutating func continueAfterFeedback(expected: Token) throws {
        try check(expected)
        guard case .feedback(let index, _) = phase else { throw RehearsalError.unavailableAction }
        advance(after: index)
    }
    private mutating func advance(after index: Int) {
        transition(to: index + 1 == script.steps.count ? .completed : .responding(index: index + 1, selectedID: nil))
    }
    public mutating func end(expected: Token) throws {
        try check(expected)
        switch phase {
        case .responding, .feedback: transition(to: .ended)
        case .completed, .ended: throw RehearsalError.unavailableAction
        }
    }
}

/// Recommendations are derived from explicit difficulty feedback only.
/// Historical review never edits the completion or requires a purchase.
public struct RevisitSuggestion: Equatable, Sendable, Identifiable {
    public let challengeID: Int
    public let path: Path
    public let dayOrdinal: Int
    public var id: Int { challengeID }
}
public extension PathProgress {
    var suggestedRevisits: [RevisitSuggestion] {
        completions.reversed().filter { $0.rating == .hard }.prefix(3).map {
            RevisitSuggestion(challengeID: $0.challengeID, path: path, dayOrdinal: $0.dayOrdinal)
        }
    }
}
