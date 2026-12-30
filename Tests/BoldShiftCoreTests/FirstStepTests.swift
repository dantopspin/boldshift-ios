import Foundation
import Testing
@testable import BoldShiftCore

private func catalog() throws -> Curriculum {
    let root = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
    return try Curriculum.load(Data(contentsOf: root.appendingPathComponent("Content/content.json")))
}
private let zone = "Asia/Aqtobe"
private let now = Date(timeIntervalSince1970: 1_798_000_000)

private func start(_ situation: PracticeSituation, line: Int? = 0, variant: Variant = .standard, done: Bool = true,
                   felt: Nerves? = nil, seed: UInt64? = 7, _ c: Curriculum) throws -> Profile {
    try Profile.startingFirstStep(timezoneID: zone, exerciseSeed: seed, situation: situation, line: line, variant: variant,
                                  done: done, felt: felt, curriculum: c, now: now)
}

@Test func everyAnswerHasItsOwnFirstStepAndTwoDaysAfterIt() throws {
    let c = try catalog(), today = try DayPolicy(timezoneID: zone).ordinal(at: now)
    #expect(Set(c.firstSteps.map(\.situation)) == Set(PracticeSituation.allCases) && c.firstSteps.count == 6)
    for first in c.firstSteps {
        let path = first.step.path
        #expect(c.contains(first.step) && c.exercise(path: path, id: first.step.id) == first.step)
        #expect(Path.allCases.allSatisfy { $0 == path || c.exercise(path: $0, id: first.step.id) == nil })
        #expect(c.lesson(for: first.step)?.choices.allSatisfy { $0.text.hasPrefix("\u{201C}") } == true)
        #expect(c.practiceContext(for: first.step.id, variant: .standard) == .privatePractice)
        // Whatever the seed would have picked.
        for seed in [nil, 1, 7, 42] as [UInt64?] {
            var p = try start(first.situation, seed: seed, c)
            #expect(p.selectedPath == path && p.preferredSituation == first.situation)
            for (offset, id) in first.next.enumerated() {
                let next = try #require(c.resolved(profile: p, path: path, day: offset + 2))
                #expect(next.id == id)
                #expect(!c.asksForNext(profile: p, path: path))
                #expect(c.pickReason(for: next, profile: p) == (offset == 0 ? .followsFirst(first.because) : nil))
                try p.mutate(path) {
                    try $0.begin(next, variant: .standard, today: today + offset + 1, entitled: false)
                    try $0.complete(next, today: today + offset + 1, entitled: false)
                }
                try c.validateHistory(p)
            }
            // From day 4 the usual choice is back.
            #expect(c.asksForNext(profile: p, path: path))
        }
    }
}

@Test func aFirstStepIsSavedInOneWriteAndSurvivesABackup() async throws {
    let c = try catalog()
    for variant in [Variant.standard, .gentle, .alternative] {
        let p = try start(.conversation, line: 2, variant: variant, felt: .little, c)
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: folder) }
        let url = folder.appendingPathComponent("progress.json")
        _ = try ProgressStore(url: url, initial: p, curriculum: c)
        let reopened = try ProgressStore(url: url, curriculum: c)
        #expect(await reopened.snapshot() == p)
        let copy = try await reopened.exportBackup()
        #expect(try ProgressStore.validateBackup(copy, curriculum: c) == p)
        let done = try #require(p.progress(for: .social).completions.first), step = try #require(c.firstStep(for: .conversation)?.step)
        #expect(done.challengeID == step.id && done.variant == variant && done.felt == .little && done.expected == nil)
        #expect(c.chosenLine(for: step, profile: p) == "\u{201C}Hi. How\u{2019}s your day going?\u{201D}")
        #expect(p.sparks(for: .social) == 1 && p.progress(for: .social).assignedChallengeID == nil)
        #expect(Path.allCases.filter { $0 != .social }.allSatisfy { p.progress(for: $0).completedCount == 0 })
    }
}

@Test func leavingTheFirstStepForLaterKeepsItWaiting() async throws {
    let c = try catalog(), step = try #require(c.firstStep(for: .call)?.step)
    var p = try start(.call, line: 1, variant: .gentle, done: false, c)
    #expect(p.progress(for: .speaking).completedCount == 0 && p.progress(for: .speaking).attempt == nil)
    #expect(c.resolved(profile: p, path: .speaking, day: 1) == step && p.plannedVariant(for: step) == .gentle)
    #expect(c.chosenLine(for: step, profile: p) == "\u{201C}Hi, I have a quick question.\u{201D}")
    #expect(c.otherExercise(profile: p, path: .speaking) == nil && !c.asksForNext(profile: p, path: .speaking))
    let folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    defer { try? FileManager.default.removeItem(at: folder) }
    let url = folder.appendingPathComponent("progress.json")
    _ = try ProgressStore(url: url, initial: p, curriculum: c)
    #expect(await (try ProgressStore(url: url, curriculum: c)).snapshot() == p)
    // Done days later, it's still step 1 and it still leads on.
    let day = try DayPolicy(timezoneID: zone).ordinal(at: now) + 5
    try p.mutate(.speaking) { try $0.begin(step, variant: .gentle, today: day, entitled: false) }
    try c.validateHistory(p)
    try p.mutate(.speaking) { try $0.complete(step, today: day, entitled: false) }
    try c.validateHistory(p)
    #expect(c.resolved(profile: p, path: .speaking, day: 2)?.id == c.firstStep(for: .call)?.next[0])
    // Nothing taken, nothing remembered.
    #expect(c.chosenLine(for: step, profile: try start(.call, line: nil, done: false, c)) == nil)
}

@Test func theOtherExerciseIsStillTheirsOnDayTwo() throws {
    let c = try catalog()
    for first in c.firstSteps {
        var p = try start(first.situation, c)
        let path = first.step.path, other = try #require(c.otherExercise(profile: p, path: path))
        #expect(other.id != first.next[0])
        try p.swapNextExercise(path: path, curriculum: c)
        #expect(c.resolved(profile: p, path: path, day: 2) == other)
        #expect(c.pickReason(for: other, profile: p) == nil)
    }
}

@Test func aFirstStepBelongsToStepOneOnItsOwnPath() throws {
    let c = try catalog(), step = try #require(c.firstStep(for: .boundary)?.step)
    var elsewhere = try Profile(timezoneID: zone, selectedPath: .assertiveness, preference: .standard, exerciseSeed: 7)
    let ordinary = try #require(c.resolved(profile: elsewhere, path: .assertiveness, day: 1))
    #expect(ordinary.id != step.id, "Only setup gives it out")
    try elsewhere.mutate(.assertiveness) {
        try $0.begin(ordinary, variant: .standard, today: 10, entitled: false)
        try $0.complete(ordinary, today: 10, entitled: false)
    }
    // The same words forged into step 2.
    let json = try JSONSerialization.jsonObject(with: JSONEncoder().encode(step)) as? [String: Any]
    var moved = try #require(json); moved["day"] = 2
    let late = try JSONDecoder().decode(Challenge.self, from: JSONSerialization.data(withJSONObject: moved))
    #expect(!c.contains(late))
    try elsewhere.mutate(.assertiveness) { try $0.begin(late, variant: .standard, today: 11, entitled: false) }
    #expect(throws: JourneyError.invalidState) { try c.validateHistory(elsewhere) }
    #expect(throws: JourneyError.unavailable) { try start(.boundary, line: 3, c) }
}

@Test func theSecondStepIsOpenOnTheFirstDayAndTheThirdIsNot() throws {
    let c = try catalog(), today = try DayPolicy(timezoneID: zone).ordinal(at: now)
    var p = try start(.conversation, c)
    let path = p.selectedPath
    #expect(p.hasOneMore(on: path, today: today))
    #expect(p.availability(on: path, today: today, entitled: false) == .ready)
    let second = try #require(c.resolved(profile: p, path: path, day: 2))
    // It has to be let in; the ordinary rule still refuses it.
    #expect(throws: JourneyError.alreadyCompletedToday) {
        try p.mutate(path) { try $0.begin(second, variant: .standard, today: today, entitled: false) }
    }
    try p.mutate(path) { try $0.begin(second, variant: .standard, today: today, entitled: false, oneMore: true) }
    try p.validate()
    #expect(p.hasOneMore(on: path, today: today))
    try p.mutate(path) { try $0.complete(second, today: today, entitled: false) }
    try c.validateHistory(p)
    try JSONDecoder().decode(Profile.self, from: JSONEncoder().encode(p)).validate()
    #expect(p.progress(for: path).completedCount == 2 && p.sparks(for: path) == 2 && p.daysInARow(today: today) == 1)
    #expect(!p.hasOneMore(on: path, today: today))
    #expect(p.availability(on: path, today: today, entitled: true) == .completeToday)
    let third = try #require(c.resolved(profile: p, path: path, day: 3))
    #expect(throws: JourneyError.alreadyCompletedToday) {
        try p.mutate(path) { try $0.begin(third, variant: .standard, today: today, entitled: true, oneMore: true) }
    }
    #expect(p.availability(on: path, today: today + 1, entitled: false) == .ready)
}

@Test func theExtraStepIsOnlyForTheFirstDayOfAll() throws {
    let c = try catalog(), today = try DayPolicy(timezoneID: zone).ordinal(at: now)
    var p = try start(.conversation, c)
    let path = p.selectedPath, other = Path.speaking
    // Not the day after, and not for someone who has already begun another path.
    #expect(!p.hasOneMore(on: path, today: today + 1))
    #expect(!p.hasOneMore(on: other, today: today))
    let first = try #require(c.challenge(path: other, day: 1))
    try p.mutate(other) {
        try $0.begin(first, variant: .standard, today: today, entitled: false)
        try $0.complete(first, today: today, entitled: false)
    }
    #expect(!p.hasOneMore(on: path, today: today) && !p.hasOneMore(on: other, today: today))
    let later = try start(.conversation, done: false, c)
    #expect(!later.hasOneMore(on: path, today: today))
}
