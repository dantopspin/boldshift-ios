import Foundation
import Testing
@testable import BoldShiftCore

private func profile() throws -> Profile { try Profile(timezoneID: "Asia/Aqtobe", selectedPath: .social, preference: .standard, exerciseSeed: 7) }
private func catalog() throws -> Curriculum {
    let root = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
    return try Curriculum.load(Data(contentsOf: root.appendingPathComponent("Content/content.json")))
}

@Test func ownChallengeLightsASparkWithoutMovingTheClimb() throws {
    var p = try profile()
    let id = UUID(), before = p.paths
    try p.addOwnChallenge(kind: .call, words: "  the \n landlord ", path: .social, today: 5, entitled: false, id: id)
    #expect(p.openChallenges.first?.title == "the landlord")
    #expect(p.sparks(for: .social) == 0)
    #expect(throws: JourneyError.invalidCompletion) { try p.finishOwnChallenge(id: id, felt: nil, path: .social, today: 5) }
    #expect(throws: JourneyError.unavailable) { try p.guessOwnChallenge(id: id, .very) }
    #expect(throws: JourneyError.invalidDate) { try p.startOwnChallenge(id: id, today: 4) }
    try p.startOwnChallenge(id: id, today: 6)
    try p.guessOwnChallenge(id: id, .very)
    #expect(throws: JourneyError.unavailable) { try p.guessOwnChallenge(id: id, .calm) }
    #expect(throws: JourneyError.invalidDate) { try p.finishOwnChallenge(id: id, felt: .calm, path: .social, today: 5) }
    // Finished after changing climbs: the spark lights where they are.
    try p.finishOwnChallenge(id: id, felt: .little, path: .speaking, today: 7)
    #expect(p.sparks(for: .speaking) == 1 && p.sparks(for: .social) == 0)
    #expect(p.daysInARow(today: 7) == 1)
    #expect(p.personalPractices.first?.outcome == .better)
    #expect(p.paths == before)
    // Done is done.
    #expect(throws: JourneyError.unavailable) { try p.finishOwnChallenge(id: id, felt: nil, path: .social, today: 8) }
    #expect(throws: JourneyError.unavailable) { try p.putBackOwnChallenge(id: id) }
    try p.validate()
    #expect(try JSONDecoder().decode(Profile.self, from: JSONEncoder().encode(p)) == p)
    try p.removeOwnChallenge(id: id)
    #expect(p.personalPractices.isEmpty && p.sparks(for: .speaking) == 0)
}

@Test func oneOwnChallengeAtATimeIsFree() throws {
    var p = try profile()
    let first = UUID()
    try p.addOwnChallenge(kind: .decline, words: "extra work", path: .social, today: 5, entitled: false, id: first)
    #expect(throws: JourneyError.locked) { try p.addOwnChallenge(kind: .call, words: "the bank", path: .social, today: 5, entitled: false) }
    let second = UUID()
    try p.addOwnChallenge(kind: .call, words: "the bank", path: .social, today: 5, entitled: true, id: second)
    // Pro has ended: both can still be done, and the one under way comes first.
    try p.startOwnChallenge(id: second, today: 6)
    #expect(p.openChallenges.map(\.id) == [second, first])
    try p.putBackOwnChallenge(id: second)
    #expect(p.openChallenges.map(\.id) == [first, second])
    for id in [first, second] {
        try p.startOwnChallenge(id: id, today: 6)
        try p.finishOwnChallenge(id: id, felt: nil, path: .social, today: 6)
    }
    try p.addOwnChallenge(kind: .other, words: "Return the jacket", path: .social, today: 6, entitled: false)
    #expect(throws: JourneyError.invalidPractice) { try p.addOwnChallenge(kind: .other, words: " \n", path: .social, today: 6, entitled: true) }
    #expect(throws: JourneyError.invalidPractice) { try p.addOwnChallenge(kind: .other, words: String(repeating: "a", count: 513), path: .social, today: 6, entitled: true) }
}

/// Files from before 29 December 2026 hold plain exercises: they open, keep no spark, and can be done the new way.
@Test func olderExercisesStillOpen() throws {
    let plain = try JSONEncoder().encode(try profile())
    var object = try #require(try JSONSerialization.jsonObject(with: plain) as? [String: Any])
    let open = UUID(), done = UUID()
    object["personalPracticeRecords"] = [
        ["id": open.uuidString, "path": "introvert", "title": "Ask a question", "createdDay": 5],
        ["id": done.uuidString, "path": "introvert", "title": "Say hello", "createdDay": 5, "completedDay": 6]]
    var p = try JSONDecoder().decode(Profile.self, from: JSONSerialization.data(withJSONObject: object))
    try p.validate()
    #expect(p.sparks(for: .social) == 0 && p.daysInARow(today: 6) == 0)
    #expect(p.openChallenges.map(\.id) == [open])
    #expect(p.openChallenges.first?.scene == .notice)
    try p.startOwnChallenge(id: open, today: 9)
    try p.finishOwnChallenge(id: open, felt: .calm, path: .social, today: 9)
    #expect(p.sparks(for: .social) == 1)
    for key in ["personalPracticeRecords", "pickedDays"] { #expect(!String(decoding: plain, as: UTF8.self).contains(key)) }
}

@Test func weeklyPersonalActivityCountsOnlySavedMomentsAndFinishedOwnChallenges() throws {
    var p = try profile()
    let old = UUID(), done = UUID(), waiting = UUID(), future = UUID()
    try p.addBraveMoment(path: .social, kind: .spokeUp, text: "", today: 9)
    try p.addBraveMoment(path: .social, kind: .spokeUp, text: "", today: 10)
    try p.addBraveMoment(path: .speaking, kind: .saidNo, text: "", today: 12)
    try p.addBraveMoment(path: .social, kind: .startedChat, text: "", today: 17)
    for (id, day) in [(old, 8), (done, 12), (waiting, 13), (future, 17)] {
        try p.addOwnChallenge(kind: .call, words: "the office", path: .social, today: day, entitled: true, id: id)
        try p.startOwnChallenge(id: id, today: day)
        if id != waiting { try p.finishOwnChallenge(id: id, felt: nil, path: .social, today: day) }
    }
    let before = p
    #expect(p.weeklyPersonalActivity(path: .social, endingAt: 16) == .init(moments: 1, challenges: 1))
    #expect(p.weeklyPersonalActivity(path: .speaking, endingAt: 16) == .init(moments: 1, challenges: 0))
    #expect(p.weeklyPersonalActivity(path: .social, endingAt: 17) == .init(moments: 1, challenges: 2))
    #expect(p.weeklyPersonalActivity(path: .social, endingAt: Int.max) == .init(moments: 0, challenges: 0))
    #expect(p == before)
}

@Test func tomorrowIsTheirsToPick() throws {
    let c = try catalog()
    var p = try profile()
    let choices = c.nextChoices(profile: p, path: .social)
    #expect(choices.map(c.isSecond) == [false, true])
    #expect(choices.count == 2 && !p.pickedNext(for: .social))
    for choice in choices + choices.reversed() {
        try p.pickNextExercise(path: .social, id: choice.id, curriculum: c)
        #expect(c.resolved(profile: p, path: .social, day: 1) == choice)
        #expect(p.pickedNext(for: .social))
    }
    #expect(throws: JourneyError.unavailable) { try p.pickNextExercise(path: .social, id: -1, curriculum: c) }
    let first = try #require(c.resolved(profile: p, path: .social, day: 1))
    try p.mutate(.social) { try $0.begin(first, variant: .standard, today: 5, entitled: false, expected: .very) }
    // Started: settled.
    #expect(c.nextChoices(profile: p, path: .social).isEmpty)
    #expect(throws: JourneyError.unavailable) { try p.pickNextExercise(path: .social, id: choices[0].id, curriculum: c) }
    try p.mutate(.social) { _ = try $0.complete(first, today: 5, entitled: false) }
    // The pick was for that step only.
    #expect(!p.pickedNext(for: .social))
    try c.validateHistory(p)
    try p.validate()
    #expect(try JSONDecoder().decode(Profile.self, from: JSONEncoder().encode(p)) == p)
}

@Test func tomorrowsReasonComesFromTheSameKindOfStep() throws {
    let c = try catalog()
    var p = try profile()
    let quiet = try #require(c.nextChoices(profile: p, path: .social).first { $0.scene == .notice })
    try p.pickNextExercise(path: .social, id: quiet.id, curriculum: c)
    let first = try #require(c.resolved(profile: p, path: .social, day: 1))
    let same = c.ordered(.social).dropFirst().first { $0.scene == first.scene }
    let other = c.ordered(.social).dropFirst().first { $0.scene != first.scene }
    #expect(c.reason(for: first, profile: p) == nil)
    try p.mutate(.social) {
        try $0.begin(first, variant: .standard, today: 5, entitled: false, expected: .very)
        _ = try $0.complete(first, today: 5, entitled: false)
        try $0.recordNerves(challengeID: first.id, felt: .calm)
    }
    // A quiet step is not evidence that a real conversation felt easier.
    if case .easierKind(_)? = c.reason(for: try #require(same), profile: p) { Issue.record("General or solo practice cannot be called interaction evidence") }
    #expect(c.reason(for: try #require(other), profile: p) == .picked(.newSkill(.exchanges)))
}

/// The first two weeks decide whether people come back, so their two choices are never alike.
@Test func earlyStepsOfferTwoKinds() throws {
    let c = try catalog()
    for path in BoldShiftCore.Path.allCases {
        for first in c.ordered(path).prefix(14) {
            var p = try Profile(timezoneID: "UTC", selectedPath: path, preference: .standard)
            for step in c.ordered(path).prefix(first.day - 1) {
                try p.mutate(path) {
                    try $0.begin(step, variant: .standard, today: step.day, entitled: true)
                    _ = try $0.complete(step, today: step.day, entitled: true)
                }
            }
            let kinds = c.nextChoices(profile: p, path: path).map(\.scene)
            #expect(kinds.count == 2 && kinds[0] != kinds[1], "\(path) step \(first.day)")
        }
    }
}

@Test func everyEventStepHasAPictureAndRehearsalsNeverStandInForRealChats() throws {
    let c = try catalog()
    for (situation, scene, table) in [(PracticeSituation.presentation, TaskScene.speak, false), (.interview, .talk, true),
                                      (.group, .talk, true), (.boundary, .talk, true), (.conversation, .talk, false)] {
        let plan = try #require(c.eventPlan(situation: situation, worry: .judged, eventDay: 19, today: 10))
        for step in plan.firstStep...plan.lastStep {
            let challenge = try #require(c.eventStep(plan, at: step))
            #expect(challenge.scene == scene && c.isSecond(challenge) == table)
        }
    }
    var p = try profile()
    try p.addEvent(situation: .conversation, worry: nil, eventDay: 14, today: 5, curriculum: c)
    let first = try #require(c.resolved(profile: p, path: .social, day: 1))
    #expect(c.nextChoices(profile: p, path: .social).isEmpty)
    try p.mutate(.social) {
        try $0.begin(first, variant: .standard, today: 5, entitled: false, expected: .very)
        _ = try $0.complete(first, today: 5, entitled: false)
        try $0.recordNerves(challengeID: first.id, felt: .calm)
    }
    let talk = try #require(c.ordered(.social).first { $0.scene == .talk })
    #expect(c.reason(for: talk, profile: p) == .general(.lastEasier))
}

@Test func privateVersionsNeverBecomeEvidenceOfRealChats() throws {
    let c = try catalog()
    for variant in [Variant.standard, .alternative] {
        var p = try profile()
        let first = try #require(c.exercise(path: .social, id: 1))
        try p.pickNextExercise(path: .social, id: first.id, curriculum: c)
        try p.mutate(.social) {
            try $0.begin(first, variant: .standard, today: 1, entitled: true)
            try $0.complete(first, today: 1, entitled: true)
        }
        let greeting = try #require(c.exercise(path: .social, id: 2))
        try p.pickNextExercise(path: .social, id: greeting.id, curriculum: c)
        try p.mutate(.social) {
            try $0.begin(greeting, variant: variant, today: 2, entitled: true, expected: .very)
            try $0.complete(greeting, today: 2, entitled: true)
            try $0.recordNerves(challengeID: greeting.id, felt: .calm)
        }
        let thank = try #require(c.exercise(path: .social, id: 1004))
        let reason = c.reason(for: thank, profile: p)
        if variant == .standard {
            #expect(reason == .easierKind(.talk))
        } else if case .easierKind(_)? = reason {
            Issue.record("Private rehearsal was used as real interaction evidence")
        }
    }
}
