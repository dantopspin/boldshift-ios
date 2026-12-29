import Foundation
import Testing
@testable import BoldShiftCore

private func catalog() throws -> Curriculum {
    let root = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
    return try Curriculum.load(Data(contentsOf: root.appendingPathComponent("Content/content.json")))
}
private let now = Date(timeIntervalSince1970: 1_798_540_000)
private func today() throws -> Int { try DayPolicy(timezoneID: "Asia/Shanghai").ordinal(at: now) }
private func titles(_ worry: EventWorry?, daysLeft: Int?) throws -> [String] {
    let c = try catalog(), day = try today()
    let plan = try #require(c.eventPlan(situation: .presentation, worry: worry, eventDay: daysLeft.map { day + $0 }, today: day))
    return (1...plan.challengeIDs.count).compactMap { c.eventStep(plan, at: $0)?.title }
}
private func started(_ plan: EventPlan, _ c: Curriculum) throws -> Profile {
    try Profile.startingEvent(timezoneID: "Asia/Shanghai", exerciseSeed: 7, plan: plan,
                              firstStep: (.quite, .little), curriculum: c, now: now)
}

@Test func climbFitsTheDaysLeft() throws {
    #expect(try titles(.forgetting, daysLeft: 9) == ["Say your opening line", "Say it to one person", "Lose your place on purpose",
        "Your point in one breath", "Three words, no script", "The first thirty seconds", "Start from the middle",
        "Two minutes for one person", "All of it, no stopping"])
    #expect(try titles(.forgetting, daysLeft: nil) == titles(.forgetting, daysLeft: 9))
    #expect(try titles(.shaking, daysLeft: 3) == ["Say your opening line", "Half speed", "All of it, no stopping"])
    #expect(try titles(.judged, daysLeft: 1) == ["Say your opening line"])
    #expect(try titles(.judged, daysLeft: 0) == ["Say your opening line"])
    #expect(try titles(.questions, daysLeft: 13).count == 12)
    #expect(try titles(nil, daysLeft: 13).count == 9)
}

@Test func everyClimbOpensWithTheLineAndGrowsOneStepAtATime() throws {
    for worry in EventWorry.allCases + [nil] {
        var shorter: [String] = []
        for days in 1...13 {
            let now = try titles(worry, daysLeft: days)
            #expect(now.first == "Say your opening line")
            #expect(now.count == min(days, worry == nil ? 9 : 12) && Set(now).count == now.count)
            #expect(Set(shorter).isSubset(of: now))
            if days > 1 { #expect(now.contains("All of it, no stopping")) }
            shorter = now
        }
    }
}

@Test func aPastEventOrAnUnwrittenSituationHasNoClimb() throws {
    let c = try catalog(), day = try today()
    #expect(c.eventPlan(situation: .presentation, worry: nil, eventDay: day - 1, today: day) == nil)
    #expect(c.eventPlan(situation: .interview, worry: nil, eventDay: nil, today: day) == nil)
    #expect(c.hasClimb(for: .presentation) && !c.hasClimb(for: .call))
}

@Test func firstWinIsSavedWithItsGuess() throws {
    let c = try catalog(), day = try today()
    let plan = try #require(c.eventPlan(situation: .presentation, worry: .judged, eventDay: day + 9, today: day, line: "  Good morning.  "))
    let profile = try started(plan, c)
    let first = try #require(profile.progress(for: .speaking).completions.first)
    #expect(profile.selectedPath == .speaking && profile.preferredSituation == .presentation)
    #expect(first.expected == .quite && first.felt == .little && first.dayOrdinal == day)
    #expect(profile.progress(for: .speaking).step(of: first.challengeID) == 1)
    #expect(c.resolved(profile: profile, path: .speaking, day: 1)?.say == "Good morning.")
    #expect(c.resolved(profile: profile, path: .speaking, day: 2)?.title == "Say it to one person")
    // One step a day still holds.
    let second = try #require(c.resolved(profile: profile, path: .speaking, day: 2))
    var copy = profile
    #expect(throws: JourneyError.alreadyCompletedToday) {
        try copy.mutate(.speaking) { try $0.begin(second, variant: .standard, today: day, entitled: true) }
    }
}

@Test func startingLaterKeepsTheClimbAndAwardsNothing() throws {
    let c = try catalog(), day = try today()
    let plan = try #require(c.eventPlan(situation: .presentation, worry: nil, eventDay: nil, today: day))
    let profile = try Profile.startingEvent(timezoneID: "Asia/Shanghai", exerciseSeed: nil, plan: plan, firstStep: nil, curriculum: c, now: now)
    #expect(profile.progress(for: .speaking).completedCount == 0 && profile.progress(for: .speaking).attempt == nil)
    #expect(c.resolved(profile: profile, path: .speaking, day: 1)?.title == "Say your opening line")
}

@Test func wholeClimbThenTheEverydayStepsFollow() throws {
    let c = try catalog(), day = try today()
    let plan = try #require(c.eventPlan(situation: .presentation, worry: .questions, eventDay: day + 9, today: day))
    var profile = try started(plan, c)
    for step in 2...11 {
        let next = try #require(c.resolved(profile: profile, path: .speaking, day: step))
        #expect(c.contains(next) && next.day == step)
        #expect((next.say != nil) == (step <= 9))
        #expect((c.otherExercise(profile: profile, path: .speaking) == nil) == (step <= 9))
        if step == 8 {
            // The free plan covers seven steps here too; nothing about access has changed.
            #expect(throws: JourneyError.locked) {
                try profile.mutate(.speaking) { try $0.begin(next, variant: .gentle, today: day + 7, entitled: false) }
            }
        }
        try profile.mutate(.speaking) {
            try $0.begin(next, variant: .gentle, today: day + step - 1, entitled: true)
            try $0.complete(next, today: day + step - 1, entitled: true)
        }
        try c.validateHistory(profile)
    }
    #expect(Set(c.resolvedOrder(profile: profile, path: .speaking).map(\.id)).count == 60)
    let ownSteps = profile.progress(for: .speaking).completions.map(\.challengeID)
    #expect(ownSteps.compactMap { profile.progress(for: .speaking).step(of: $0) } == Array(1...11))
}

@Test func otherPathsAndOlderFilesAreUnchanged() throws {
    let c = try catalog(), day = try today()
    let plain = try Profile(timezoneID: "Asia/Shanghai", selectedPath: .social, preference: .standard, exerciseSeed: 7)
    let withEvent = try started(#require(c.eventPlan(situation: .presentation, worry: nil, eventDay: nil, today: day)), c)
    for path in [Path.social, .assertiveness] {
        #expect(c.resolvedOrder(profile: plain, path: path) == c.resolvedOrder(profile: withEvent, path: path))
    }
    // A file from before events has no such key, and never gains one by itself.
    let data = try JSONEncoder().encode(plain)
    #expect(!String(decoding: data, as: UTF8.self).contains("\"event\""))
    let old = try JSONDecoder().decode(Profile.self, from: data)
    #expect(old == plain && old.event == nil)
    try c.validateHistory(old)
    #expect(c.resolvedOrder(profile: old, path: .speaking).allSatisfy { $0.say == nil })
}

@Test func damagedPlansAndForeignStepsAreRefused() throws {
    let c = try catalog(), day = try today()
    let plan = try #require(c.eventPlan(situation: .presentation, worry: nil, eventDay: nil, today: day))
    var profile = try started(plan, c)
    profile.event = EventPlan(situation: .presentation, worry: nil, eventDay: nil, path: .speaking, firstStep: 1, challengeIDs: [1], line: nil)
    #expect(throws: JourneyError.invalidState) { try c.validateHistory(profile) }
    let long = String(repeating: "a", count: EventPlan.maximumLineBytes + 1)
    #expect(c.eventPlan(situation: .presentation, worry: nil, eventDay: nil, today: day, line: long) == nil)
    let step = try #require(c.eventStep(plan, at: 3))
    #expect(c.contains(step) && c.exercise(path: .speaking, id: step.id) != nil && c.exercise(path: .social, id: step.id) == nil)
}

@Test func eventClimbSurvivesSavingAndBackup() async throws {
    let folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
    defer { try? FileManager.default.removeItem(at: folder) }
    let c = try catalog(), day = try today()
    let plan = try #require(c.eventPlan(situation: .presentation, worry: .shaking, eventDay: day + 5, today: day, line: "Good morning."))
    let profile = try started(plan, c)
    let url = folder.appendingPathComponent("progress.json")
    let store = try ProgressStore(url: url, initial: profile, curriculum: c)
    let backup = try await store.exportBackup()
    #expect(await (try ProgressStore(url: url, curriculum: c)).snapshot() == profile)
    let other = folder.appendingPathComponent("other/progress.json")
    try ProgressStore.installBackup(at: other, from: backup, curriculum: c)
    #expect(await (try ProgressStore(url: other, curriculum: c)).snapshot() == profile)
}

/// What "Making your climb" says about a plan has to be true of that plan.
@Test func theFactsShownWhileMakingAPlanAreTrue() throws {
    let c = try catalog(), day = try today()
    func plan(_ worry: EventWorry?, _ daysLeft: Int?) throws -> EventPlan {
        try #require(c.eventPlan(situation: .presentation, worry: worry, eventDay: daysLeft.map { day + $0 }, today: day))
    }
    for worry in EventWorry.allCases {
        #expect(try c.worrySteps(in: plan(worry, 9)) == 3)
        #expect(try c.endsWithRunThrough(plan(worry, 9)) == true)
        #expect(try c.worrySteps(in: plan(worry, 1)) == 0)
    }
    #expect(try c.worrySteps(in: plan(nil, 9)) == 0)
    // With the most room, doing it for two people comes after the run-through.
    #expect(try c.endsWithRunThrough(plan(.forgetting, 12)) == false)
    // One day holds only the opening line.
    #expect(try c.endsWithRunThrough(plan(.forgetting, 1)) == nil)
    #expect(try c.endsWithRunThrough(plan(.forgetting, 2)) == true)
}
