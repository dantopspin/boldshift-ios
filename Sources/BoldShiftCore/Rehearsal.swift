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

/// Each part has independently valid alternatives. There is no preferred answer
/// or linguistic grading; the user builds a message and explores its effects.
public struct CompositionPart: Equatable, Sendable, Identifiable {
    public let id: String
    public let label: String
    public let options: [RehearsalChoice]
    public init(id: String, label: String, options: [RehearsalChoice]) {
        self.id = id; self.label = label; self.options = options
    }
}

public enum RehearsalFormat: Equatable, Sendable {
    case responseSelection([RehearsalChoice])
    case dialogue([RehearsalChoice])
    case guidedPractice
    case composition([CompositionPart])
    public var choices: [RehearsalChoice] {
        switch self {
        case .responseSelection(let choices), .dialogue(let choices): choices
        case .guidedPractice, .composition: []
        }
    }
}

/// A bounded reply to the immediately preceding submitted choice.
/// Both prompt and choices are authored together, not generated.
public struct DialogueReply: Equatable, Sendable {
    public let prompt: String
    public let choices: [RehearsalChoice]
    public init(prompt: String, choices: [RehearsalChoice]) {
        self.prompt = prompt; self.choices = choices
    }
}

public struct RehearsalStep: Equatable, Sendable, Identifiable {
    public let id: String
    public let prompt: String
    public let format: RehearsalFormat
    public let replies: [String: DialogueReply]
    public init(id: String, prompt: String, format: RehearsalFormat, replies: [String: DialogueReply] = [:]) {
        self.id = id; self.prompt = prompt; self.format = format; self.replies = replies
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
        for (index, step) in steps.enumerated() {
            guard valid(step.id, max: 128), valid(step.prompt) else { throw RehearsalError.invalidScript }
            if !step.replies.isEmpty {
                // Only one adjacent choice-dependent reply, no recursive graphs.
                guard index > 0, case .dialogue = step.format,
                      steps[index - 1].replies.isEmpty,
                      Set(step.replies.keys) == Set(steps[index - 1].format.choices.map(\.id)),
                      !steps[index - 1].format.choices.isEmpty,
                      step.replies.values.allSatisfy({ reply in
                          valid(reply.prompt) && (2...4).contains(reply.choices.count) &&
                          Set(reply.choices.map(\.id)).count == reply.choices.count &&
                          reply.choices.allSatisfy { valid($0.id, max: 128) && valid($0.text) && valid($0.perspective) }
                      }) else { throw RehearsalError.invalidScript }
            }
            switch step.format {
            case .guidedPractice: break
            case .composition(let parts):
                guard (2...4).contains(parts.count), Set(parts.map(\.id)).count == parts.count,
                      parts.allSatisfy({ part in
                          valid(part.id, max: 128) && valid(part.label) && (2...4).contains(part.options.count) &&
                          Set(part.options.map(\.id)).count == part.options.count &&
                          part.options.allSatisfy { valid($0.id, max: 128) && valid($0.text) && valid($0.perspective) }
                      }) else { throw RehearsalError.invalidScript }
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
        case composing(index: Int, selections: [String?])
        case compositionFeedback(index: Int, selections: [String])
        case completed
        case ended
    }
    public struct Token: Equatable, Sendable {
        fileprivate let sessionID: UUID
        fileprivate let revision: UUID
    }
    public let id: UUID
    public let script: RehearsalScript
    public private(set) var phase: Phase
    private var revision = UUID()
    private var previousChoiceID: String?
    public init(script: RehearsalScript, id: UUID = UUID()) {
        self.id = id; self.script = script
        phase = Self.initialPhase(script: script, index: 0)
    }
    private static func initialPhase(script: RehearsalScript, index: Int) -> Phase {
        if case .composition(let parts) = script.steps[index].format {
            return .composing(index: index, selections: Array(repeating: nil, count: parts.count))
        }
        return .responding(index: index, selectedID: nil)
    }
    public var token: Token { Token(sessionID: id, revision: revision) }
    public var currentStep: RehearsalStep? {
        switch phase {
        case .responding(let index, _), .feedback(let index, _), .composing(let index, _), .compositionFeedback(let index, _): resolvedStep(index)
        case .completed, .ended: nil
        }
    }
    private func resolvedStep(_ index: Int) -> RehearsalStep {
        let step = script.steps[index]
        if let previousChoiceID, let reply = step.replies[previousChoiceID] {
            return RehearsalStep(id: step.id, prompt: reply.prompt, format: .dialogue(reply.choices))
        }
        return step
    }
    public var completedParts: Int {
        switch phase {
        case .responding(let index, _), .feedback(let index, _), .composing(let index, _), .compositionFeedback(let index, _): index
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
    public var compositionSelections: [RehearsalChoice?] {
        guard let currentStep, case .composition(let parts) = currentStep.format else { return [] }
        let ids: [String?]
        switch phase {
        case .composing(_, let selections): ids = selections
        case .compositionFeedback(_, let selections): ids = selections.map(Optional.some)
        default: return []
        }
        return zip(parts, ids).map { pair in
            pair.0.options.first { $0.id == pair.1 }
        }
    }
    /// Display selected parts separately as needed for localization/accessibility.
    public var composedResponse: String? {
        let selected = compositionSelections
        guard !selected.isEmpty, selected.allSatisfy({ $0 != nil }) else { return nil }
        return selected.compactMap { $0?.text }.joined(separator: " ")
    }
    public var compositionPerspectives: [String] {
        guard case .compositionFeedback = phase else { return [] }
        return compositionSelections.compactMap { $0?.perspective }
    }
    public var expression: PipExpression {
        switch phase {
        case .responding: currentStep?.format == .guidedPractice ? .listening : .curious
        case .composing: .curious
        case .feedback, .compositionFeedback: .encouraging
        case .completed: .celebrating
        case .ended: .resting
        }
    }
    public var canSubmit: Bool {
        switch phase {
        case .responding(_, let selected): return currentStep?.format == .guidedPractice || selected != nil
        case .composing: return composedResponse != nil
        default: return false
        }
    }
    private func check(_ expected: Token) throws {
        guard expected == token else { throw RehearsalError.staleAction }
    }
    private mutating func transition(to next: Phase) {
        phase = next; revision = UUID()
    }
    public mutating func select(_ choiceID: String, expected: Token) throws {
        try check(expected)
        guard case .responding(let index, _) = phase else { throw RehearsalError.unavailableAction }
        guard resolvedStep(index).format.choices.contains(where: { $0.id == choiceID })
        else { throw RehearsalError.invalidChoice }
        transition(to: .responding(index: index, selectedID: choiceID))
    }
    public mutating func selectPart(_ partID: String, choiceID: String, expected: Token) throws {
        try check(expected)
        guard case .composing(let index, var selections) = phase,
              case .composition(let parts) = script.steps[index].format else { throw RehearsalError.unavailableAction }
        guard let partIndex = parts.firstIndex(where: { $0.id == partID }),
              parts[partIndex].options.contains(where: { $0.id == choiceID }) else { throw RehearsalError.invalidChoice }
        selections[partIndex] = choiceID
        transition(to: .composing(index: index, selections: selections))
    }
    public mutating func submit(expected: Token) throws {
        try check(expected)
        guard canSubmit else { throw RehearsalError.unavailableAction }
        switch phase {
        case .responding(let index, let selected):
            if let selected { transition(to: .feedback(index: index, choiceID: selected)) }
            else { advance(after: index) }
        case .composing(let index, let selections):
            transition(to: .compositionFeedback(index: index, selections: selections.compactMap { $0 }))
        default: throw RehearsalError.unavailableAction
        }
    }
    public mutating func exploreAnotherResponse(expected: Token) throws {
        try check(expected)
        switch phase {
        case .feedback(let index, _), .compositionFeedback(let index, _):
            transition(to: Self.initialPhase(script: script, index: index))
        default: throw RehearsalError.unavailableAction
        }
    }
    public mutating func continueAfterFeedback(expected: Token) throws {
        try check(expected)
        switch phase {
        case .feedback(let index, let choice): advance(after: index, choice: choice)
        case .compositionFeedback(let index, _): advance(after: index)
        default: throw RehearsalError.unavailableAction
        }
    }
    private mutating func advance(after index: Int, choice: String? = nil) {
        previousChoiceID = choice
        transition(to: index + 1 == script.steps.count ? .completed : Self.initialPhase(script: script, index: index + 1))
    }
    /// Invalidate render callbacks when a covering interruption ends.
    /// The owner must withhold the session while suspended.
    mutating func invalidateActions() { revision = UUID() }

    public mutating func end(expected: Token) throws {
        try check(expected)
        switch phase {
        case .responding, .feedback, .composing, .compositionFeedback: transition(to: .ended)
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
