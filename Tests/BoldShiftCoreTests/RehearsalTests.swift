import Foundation
import Testing
@testable import BoldShiftCore

@Test func rehearsalLibraryHasThreePartsForEverySituation() throws {
    var ids = Set<String>()
    for situation in PracticeSituation.allCases {
        let script = try RehearsalLibrary.script(for: situation)
        #expect(script.situation == situation)
        #expect(script.steps.count == 3)
        #expect(script.steps[0].format.choices.count == 3)
        #expect(script.steps[1].format.choices.count == 2)
        #expect(script.steps[2].format == .guidedPractice)
        let inserted = ids.insert(script.id).inserted
        #expect(inserted)
    }
}
@Test func rehearsalFeedbackRetryAndStaleActionAreExplicit() throws {
    var session = RehearsalSession(script: try RehearsalLibrary.script(for: .boundary))
    let initial = session.token
    #expect(!session.canSubmit)
    #expect(throws: RehearsalError.unavailableAction) { try session.submit(expected: initial) }
    #expect(throws: RehearsalError.invalidChoice) { try session.select("unknown", expected: initial) }
    #expect(session.token == initial)
    try session.select("decline", expected: initial)
    #expect(session.canSubmit)
    #expect(session.perspective == nil)
    #expect(throws: RehearsalError.staleAction) { try session.submit(expected: initial) }
    let selected = session.token
    try session.submit(expected: selected)
    #expect(session.perspective != nil)
    #expect(session.expression == .encouraging)
    #expect(session.completedParts == 0)
    let feedback = session.token
    try session.exploreAnotherResponse(expected: feedback)
    #expect(session.selectedChoice == nil)
    #expect(throws: RehearsalError.staleAction) { try session.continueAfterFeedback(expected: feedback) }
    let retry = session.token
    try session.select("negotiate", expected: retry)
    let retrySelected = session.token
    try session.submit(expected: retrySelected)
    let retryFeedback = session.token
    try session.continueAfterFeedback(expected: retryFeedback)
    #expect(session.completedParts == 1)
}
@Test func rehearsalCompletesWithoutMutatingJourneyAndRejectsDuplicateFinish() throws {
    let profile = try Profile(timezoneID: "Asia/Aqtobe", selectedPath: .social, preference: .standard)
    var session = RehearsalSession(script: try RehearsalLibrary.script(for: .conversation))
    for index in 0..<2 {
        let step = try #require(session.currentStep)
        let choice = try #require(step.format.choices.first)
        let a = session.token
        try session.select(choice.id, expected: a)
        let b = session.token
        try session.submit(expected: b)
        let c = session.token
        try session.continueAfterFeedback(expected: c)
        #expect(session.completedParts == index + 1)
    }
    #expect(session.canSubmit)
    let final = session.token
    try session.submit(expected: final)
    #expect(session.phase == .completed)
    #expect(session.expression == .celebrating)
    #expect(session.completedParts == 3)
    #expect(throws: RehearsalError.staleAction) { try session.submit(expected: final) }
    #expect(profile.progress(for: .social).completedCount == 0)
    #expect(profile.progress(for: .social).xp == 0)
}
@Test func rehearsalCancelAndForeignSessionTokenCannotAdvance() throws {
    let script = try RehearsalLibrary.script(for: .call)
    var first = RehearsalSession(script: script)
    let other = RehearsalSession(script: script)
    #expect(throws: RehearsalError.staleAction) { try first.select("direct", expected: other.token) }
    let token = first.token
    try first.end(expected: token)
    #expect(first.phase == .ended)
    #expect(first.currentStep == nil)
    let ended = first.token
    #expect(throws: RehearsalError.unavailableAction) { try first.submit(expected: ended) }
}
@Test func invalidRehearsalScriptRejectsDuplicateChoicesAndEmptySteps() throws {
    let choice = RehearsalChoice(id: "a", text: "A", perspective: "Context")
    let invalid = RehearsalStep(id: "one", prompt: "Prompt", format: .dialogue([choice, choice]))
    #expect(throws: RehearsalError.invalidScript) {
        try RehearsalScript(id: "bad", situation: .call, title: "Bad", steps: [invalid])
    }
    #expect(throws: RehearsalError.invalidScript) {
        try RehearsalScript(id: "empty", situation: .call, title: "Empty", steps: [])
    }
}
@Test func onboardingRequiresSelectionsAndDurableSaveAcknowledgment() throws {
    var flow = OnboardingFlow()
    try flow.start()
    #expect(throws: RehearsalError.unavailableAction) { try flow.next() }
    try flow.choose(path: .speaking)
    try flow.next()
    try flow.choose(situation: .presentation)
    try flow.next()
    try flow.choose(preference: .gentle)
    try flow.next()
    let intro = try flow.introduction()
    #expect(intro.script.situation == .presentation)
    #expect(throws: RehearsalError.unavailableAction) { try flow.finishIntroduction(intro) }
    try flow.skipIntroduction()
    let id = UUID()
    let selection = try flow.beginSave(id: id)
    #expect(selection.path == .speaking)
    #expect(flow.stage == .saving(id))
    let stale = flow.resolveSave(id: UUID(), success: true)
    #expect(!stale)
    let failed = flow.resolveSave(id: id, success: false)
    #expect(failed)
    #expect(flow.stage == .readyToSave)
    let second = UUID()
    _ = try flow.beginSave(id: second)
    let saved = flow.resolveSave(id: second, success: true)
    #expect(saved)
    #expect(flow.stage == .finished)
}
@Test func onboardingBackPreservesAnswersAndIntroIsPathSpecific() throws {
    var flow = OnboardingFlow()
    try flow.start()
    try flow.choose(path: .social)
    try flow.next()
    try flow.choose(situation: .conversation)
    try flow.back()
    try flow.choose(path: .assertiveness)
    try flow.next()
    #expect(flow.situation == .conversation)
    try flow.next()
    try flow.choose(preference: .standard)
    try flow.next()
    let intro = try flow.introduction()
    #expect(intro.script.situation == .boundary)
    var session = intro
    for _ in 0..<2 {
        let step = try #require(session.currentStep)
        let choice = try #require(step.format.choices.first)
        let a = session.token
        try session.select(choice.id, expected: a)
        let b = session.token
        try session.submit(expected: b)
        let c = session.token
        try session.continueAfterFeedback(expected: c)
    }
    try flow.finishIntroduction(session)
    #expect(flow.stage == .readyToSave)
}
private func rehearsalTestChallenge(_ day: Int, path: Path = .social) throws -> Challenge {
    let data: [String: Any] = ["id": day, "day": day, "title": "Practice", "description": "Practice privately",
        "difficulty": "easy", "baseXP": 50, "category": "practice", "proTip": "Take your time",
        "path": path.rawValue, "gentle": "Gentle practice", "alternative": "Private practice"]
    return try JSONDecoder().decode(Challenge.self, from: JSONSerialization.data(withJSONObject: data))
}
@Test func mapExplorationCannotAlterProgressAndReturnsToCurrentCamp() throws {
    var progress = PathProgress()
    var map = MapExploration(progress: progress)
    try map.viewCamp(9, progress: progress)
    #expect(map.showsReturnToPip(progress: progress))
    #expect(map.preview(step: 60, progress: progress, today: 1, entitled: false) == .ahead)
    #expect(map.preview(step: 1, progress: progress, today: 1, entitled: false) == .current(.ready))
    #expect(map.preview(step: Int.max, progress: progress, today: 1, entitled: false) == nil)
    #expect(throws: JourneyError.unavailable) { try map.viewCamp(10, progress: progress) }
    let first = try rehearsalTestChallenge(1)
    try progress.begin(first, variant: .standard, today: 1, entitled: false)
    _ = try progress.complete(first, today: 1, entitled: false)
    #expect(map.preview(step: 1, progress: progress, today: 1, entitled: false) == .completed)
    #expect(map.preview(step: 2, progress: progress, today: 1, entitled: false) == .current(.completeToday))
    map.returnToPip(progress: progress)
    #expect(!map.showsReturnToPip(progress: progress))
    let other = PathProgress(path: .speaking)
    map.reconcile(with: other)
    #expect(map.path == .speaking)
    #expect(map.preview(step: 1, progress: progress, today: 2, entitled: false) == nil)
}
@Test func revisitSuggestionsOnlyUseExplicitHardRatingsAndDoNotModifyProgress() throws {
    var progress = PathProgress()
    for day in 1...6 {
        let challenge = try rehearsalTestChallenge(day)
        try progress.begin(challenge, variant: .standard, today: day, entitled: false)
        _ = try progress.complete(challenge, today: day, entitled: false)
        if day != 2 { try progress.rate(challengeID: challenge.id, rating: day == 6 ? .right : .hard) }
    }
    let before = progress
    #expect(progress.suggestedRevisits.map(\.challengeID) == [5,4,3])
    #expect(progress == before)
}
