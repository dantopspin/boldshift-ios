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

/// The calendar used to stop after next week, so a Saturday reached only 7 days ahead.
@Test func theCalendarReachesTwoFullWeeksOnEveryWeekday() {
    for weekday in 0..<7 {
        let today = 700 + weekday
        let days = EventDays(today: today, weekday: weekday)
        #expect(days.offered == today...(today + 14))
        #expect(days.shown == 700..<721)
        // Moving a date still offers every day left in its four weeks.
        let moving = EventDays(today: today, weekday: weekday, weeks: 4)
        #expect(moving.shown == 700..<728 && moving.offered == today...727)
    }
}

@Test func everyClimbOpensWithTheLineAndGrowsOneStepAtATime() throws {
    for worry in EventWorry.allCases + [nil] {
        var shorter: [String] = []
        for days in 1...EventDays.reach {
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
    #expect(c.eventPlan(situation: .call, worry: nil, eventDay: nil, today: day) == nil)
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
    // A plan has one step for each day, so the first day has no extra one.
    #expect(!profile.hasOneMore(on: .speaking, today: day))
    #expect(profile.availability(on: .speaking, today: day, entitled: true) == .completeToday)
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

// MARK: - The day moves, days are missed, and it ends

private func planned(_ worry: EventWorry?, daysLeft: Int?, _ c: Curriculum) throws -> Profile {
    let day = try today()
    return try started(#require(c.eventPlan(situation: .presentation, worry: worry, eventDay: daysLeft.map { day + $0 }, today: day, line: "Good morning.")), c)
}
private func finishNext(_ profile: inout Profile, on day: Int, _ c: Curriculum) throws {
    let step = try #require(c.resolved(profile: profile, path: .speaking, day: profile.progress(for: .speaking).completedCount + 1))
    try profile.mutate(.speaking) {
        try $0.begin(step, variant: .standard, today: day, entitled: true)
        try $0.complete(step, today: day, entitled: true)
    }
    try c.validateHistory(profile)
}
private func upcoming(_ profile: Profile, _ c: Curriculum) -> [String] {
    let done = profile.progress(for: .speaking).completedCount
    return (0..<profile.eventStepsLeft).compactMap { c.resolved(profile: profile, path: .speaking, day: done + 1 + $0)?.title }
}

@Test func countdownFollowsTheCalendar() throws {
    let c = try catalog(), day = try today()
    var profile = try planned(nil, daysLeft: 5, c)
    #expect(profile.eventPhase(today: day) == .counting(days: 5))
    #expect(profile.eventPhase(today: day + 5) == .today)
    #expect(profile.eventPhase(today: day + 6) == .after(days: 1))
    #expect(profile.eventPhase(today: day + 13) == .after(days: 8))
    var missed = profile
    missed.refitEvent(today: day + 13, curriculum: c)
    #expect(missed.eventStepsLeft == 0 && missed.eventPhase(today: day + 13) == nil)
    try profile.closeEvent(.better)
    #expect(profile.eventPhase(today: day + 6) == nil && profile.event?.outcome == .better)
    #expect(throws: JourneyError.self) { try profile.closeEvent(.harder) }
    #expect(throws: JourneyError.self) { try profile.moveEvent(to: day + 9, today: day, curriculum: c) }
}

@Test func movingItKeepsWhatIsDoneAndRefillsTheRest() throws {
    let c = try catalog(), day = try today()
    var profile = try planned(.judged, daysLeft: 6, c)
    try finishNext(&profile, on: day + 1, c)
    let before = profile.progress(for: .speaking), left = profile.eventStepsLeft
    #expect(left == 4)
    try profile.moveEvent(to: day + 11, today: day + 2, curriculum: c)
    #expect(profile.progress(for: .speaking) == before && profile.eventStepsLeft == 9)
    let ids = Set(before.completions.map(\.challengeID))
    #expect(Array(profile.event?.challengeIDs.prefix(2) ?? []) == before.completions.map(\.challengeID))
    #expect(ids.isDisjoint(with: profile.event?.challengeIDs.dropFirst(2) ?? []))
    #expect(upcoming(profile, c).contains("All of it, no stopping"))
    // The words they wrote stay with the step they were written for.
    #expect(c.resolved(profile: profile, path: .speaking, day: 1)?.say == "Good morning.")
    try profile.moveEvent(to: day + 3, today: day + 2, curriculum: c)
    #expect(upcoming(profile, c) == ["All of it, no stopping"])
    #expect(throws: JourneyError.self) { try profile.moveEvent(to: day + 1, today: day + 2, curriculum: c) }
    try profile.moveEvent(to: nil, today: day + 2, curriculum: c)
    #expect(profile.eventPhase(today: day + 2) == .unscheduled && profile.eventStepsLeft == 7)
    try profile.validate(); try c.validateHistory(profile)
    #expect(try JSONDecoder().decode(Profile.self, from: JSONEncoder().encode(profile)) == profile)
}

@Test func missedDaysShortenThePlanAndKeepTheRunThrough() throws {
    let c = try catalog(), day = try today()
    for worry in EventWorry.allCases + [nil] {
        for length in 1...13 {
            var profile = try planned(worry, daysLeft: length, c)
            let first = profile
            profile.refitEvent(today: day, curriculum: c)
            #expect(profile == first)
            for now in (day + 1)...(day + length + 2) {
                profile.refitEvent(today: now, curriculum: c)
                let days = day + length - now
                #expect(profile.eventStepsLeft <= max(days, 0))
                if days > 0 && length > 1 { #expect(upcoming(profile, c).contains("All of it, no stopping")) }
                let once = profile
                profile.refitEvent(today: now, curriculum: c)
                #expect(profile == once)
                try profile.validate(); try c.validateHistory(profile)
            }
        }
    }
}

@Test func aStepAlreadyBegunStaysNextWhenThePlanChanges() throws {
    let c = try catalog(), day = try today()
    var profile = try planned(nil, daysLeft: 6, c)
    let begun = try #require(c.resolved(profile: profile, path: .speaking, day: 2))
    try profile.mutate(.speaking) { try $0.begin(begun, variant: .standard, today: day + 1, entitled: false) }
    let previous = profile
    try profile.moveEvent(to: day + 3, today: day + 1, curriculum: c)
    try profile.validateTransition(from: previous); try c.validateHistory(profile)
    #expect(upcoming(profile, c) == [begun.title, "All of it, no stopping"])
    try profile.moveEvent(to: day + 1, today: day + 1, curriculum: c)
    #expect(upcoming(profile, c) == [begun.title])
}

@Test func afterwardsTheEverydayStepsCarryOnAndANewDateBringsItsStepsBack() throws {
    let c = try catalog(), day = try today()
    var profile = try planned(nil, daysLeft: 2, c)
    try finishNext(&profile, on: day + 1, c)
    // An ordinary step on the day itself, then the date turns out to have moved.
    try finishNext(&profile, on: day + 2, c)
    #expect(profile.progress(for: .speaking).completions.last?.challengeID == c.offered(path: .speaking, day: 3, seed: 7)?.id)
    var over = profile
    try over.closeEvent(.cancelled)
    #expect(over.progress(for: .speaking) == profile.progress(for: .speaking))
    #expect(c.resolved(profile: over, path: .speaking, day: 4)?.id == c.offered(path: .speaking, day: 4, seed: 7)?.id)
    try profile.moveEvent(to: day + 6, today: day + 3, curriculum: c)
    #expect(profile.eventStepsLeft == 3)
    while profile.eventStepsLeft > 0 { try finishNext(&profile, on: day + 6 - profile.eventStepsLeft, c) }
    try profile.validate()
}

@Test func plansSavedBeforeTheCountdownStillOpen() throws {
    let c = try catalog()
    let profile = try planned(.shaking, daysLeft: 5, c)
    let data = try JSONEncoder().encode(profile)
    #expect(!String(decoding: data, as: UTF8.self).contains("outcome"))
    #expect(try JSONDecoder().decode(Profile.self, from: data) == profile)
}

// MARK: - Added after setup

@Test func aPresentationCanBeAddedLaterWithoutTouchingProgress() throws {
    let c = try catalog(), day = try today()
    var profile = try Profile(timezoneID: "Asia/Shanghai", selectedPath: .social, preference: .standard, exerciseSeed: 7)
    for step in 1...4 { try finishNext(&profile, on: day - 5 + step, c) }
    let before = profile
    #expect(throws: JourneyError.self) { try profile.addEvent(situation: .call, worry: nil, eventDay: day + 3, today: day, curriculum: c) }
    #expect(throws: JourneyError.self) { try profile.addEvent(situation: .presentation, worry: nil, eventDay: day - 1, today: day, curriculum: c) }
    #expect(profile == before)
    try profile.addEvent(situation: .presentation, worry: .judged, eventDay: day + 9, today: day, curriculum: c)
    #expect(profile.selectedPath == .social && profile.progress(for: .speaking) == before.progress(for: .speaking))
    #expect(profile.eventStepsLeft == 9 && upcoming(profile, c).first == "Say your opening line")
    #expect(profile.event?.firstStep == 5 && upcoming(profile, c).last == "All of it, no stopping")
    try profile.validate(); try profile.validateTransition(from: before); try c.validateHistory(profile)
    // One at a time.
    #expect(throws: JourneyError.self) { try profile.addEvent(situation: .presentation, worry: nil, eventDay: nil, today: day, curriculum: c) }
    while profile.eventStepsLeft > 0 { try finishNext(&profile, on: day + 9 - profile.eventStepsLeft, c) }
}

@Test func aSecondPresentationOffersOnlyWhatIsLeft() throws {
    let c = try catalog(), day = try today()
    var profile = try planned(nil, daysLeft: 5, c)
    while profile.eventStepsLeft > 0 { try finishNext(&profile, on: day + 5 - profile.eventStepsLeft, c) }
    let done = Set(profile.progress(for: .speaking).completions.map(\.challengeID))
    try profile.closeEvent(.better)
    try profile.addEvent(situation: .presentation, worry: .shaking, eventDay: day + 20, today: day + 8, curriculum: c)
    #expect(profile.eventStepsLeft == 7)
    let next = profile.event.map { $0.challengeIDs.suffix(profile.eventStepsLeft) } ?? []
    #expect(done.isDisjoint(with: next))
    while profile.eventStepsLeft > 0 { try finishNext(&profile, on: day + 15 - profile.eventStepsLeft, c) }
    // Everything has been done: the day still counts down, with nothing to repeat.
    try profile.closeEvent(.expected)
    try profile.addEvent(situation: .presentation, worry: .shaking, eventDay: day + 30, today: day + 21, curriculum: c)
    #expect(profile.eventStepsLeft == 0 && profile.eventPhase(today: day + 21) == .counting(days: 9))
    try profile.validate(); try c.validateHistory(profile)
}

@Test func addingOneForTodayOrAfterAStartedStepIsSafe() throws {
    let c = try catalog(), day = try today()
    var profile = try Profile(timezoneID: "Asia/Shanghai", selectedPath: .speaking, preference: .standard, exerciseSeed: 7)
    try finishNext(&profile, on: day - 1, c)
    let begun = try #require(c.resolved(profile: profile, path: .speaking, day: 2))
    try profile.mutate(.speaking) { try $0.begin(begun, variant: .standard, today: day, entitled: false) }
    let previous = profile
    try profile.addEvent(situation: .presentation, worry: nil, eventDay: day, today: day, curriculum: c)
    #expect(profile.eventPhase(today: day) == .today)
    #expect(c.resolved(profile: profile, path: .speaking, day: 2)?.id == begun.id)
    try profile.validate(); try profile.validateTransition(from: previous); try c.validateHistory(profile)
    try profile.moveEvent(to: day + 4, today: day, curriculum: c)
    #expect(c.resolved(profile: profile, path: .speaking, day: 2)?.id == begun.id)
    #expect(c.resolved(profile: profile, path: .speaking, day: 3)?.title == "Say your opening line")
}

@Test func firstWinCanSkipEitherOrBothNervesQuestions() throws {
    let c = try catalog(), day = try today()
    let plan = try #require(c.eventPlan(situation: .presentation, worry: nil, eventDay: day + 4, today: day))
    let choices: [(Nerves?, Nerves?)] = [(nil, nil), (.quite, nil), (nil, .little), (.quite, .little)]
    for (expected, felt) in choices {
        let profile = try Profile.startingEvent(timezoneID: "Asia/Shanghai", exerciseSeed: 7, plan: plan,
                                                firstStep: (expected, felt), curriculum: c, now: now)
        let first = try #require(profile.progress(for: .speaking).completions.first)
        #expect(first.expected == expected && first.felt == felt)
        #expect(profile.progress(for: .speaking).completedCount == 1)
        #expect(try JSONDecoder().decode(Profile.self, from: JSONEncoder().encode(profile)) == profile)
    }
}

@Test func openingLineValidationHandlesMultiscalarCharactersAndEmptyText() throws {
    let c = try catalog(), day = try today()
    let oversized = String(repeating: "👨‍👩‍👧‍👦", count: 60)
    #expect(oversized.count <= EventPlan.maximumLineCharacters && oversized.utf8.count > EventPlan.maximumLineBytes)
    #expect(!EventPlan.acceptsLine(oversized))
    #expect(c.eventPlan(situation: .presentation, worry: nil, eventDay: nil, today: day, line: oversized) == nil)
    #expect(!EventPlan.acceptsLine("  \n "))
    #expect(!EventPlan.acceptsLine(String(repeating: "a", count: 141)))
    let valid = String(repeating: "你", count: 140)
    #expect(EventPlan.acceptsLine(valid))
    let plan = try #require(c.eventPlan(situation: .presentation, worry: nil, eventDay: nil, today: day, line: "  " + valid))
    #expect(c.openingLine(of: plan) == valid)
    #expect(c.eventPlan(situation: .presentation, worry: nil, eventDay: Int.max, today: Int.min) == nil)
}

@Test func eventHistoryMustMatchItsCurrentSlotAndCannotReofferAnEarnedID() throws {
    let c = try catalog(), day = try today()
    let plan = try #require(c.eventPlan(situation: .presentation, worry: nil, eventDay: day + 4, today: day))
    var profile = try started(plan, c)
    let wrong = try #require(c.eventStep(plan, at: 3))
    let bad = try #require(c.eventChallenge(id: wrong.id, path: .speaking, day: 2, line: nil))
    try profile.mutate(.speaking) { try $0.begin(bad, variant: .standard, today: day + 1, entitled: false) }
    #expect(throws: JourneyError.invalidState) { try c.validateHistory(profile) }
    profile = try started(plan, c)
    profile.event = EventPlan(situation: .presentation, worry: nil, eventDay: nil, path: .speaking,
                              firstStep: 2, challengeIDs: [plan.challengeIDs[0]], line: nil)
    #expect(throws: JourneyError.invalidState) { try c.validateHistory(profile) }
    // No event plan at all cannot authorize event-only history.
    profile.event = nil
    #expect(throws: JourneyError.invalidState) { try c.validateHistory(profile) }
}

@Test func aClosedPlanKeepsABegunStepThenUsesOrdinarySlots() throws {
    let c = try catalog(), day = try today()
    var profile = try planned(nil, daysLeft: 6, c)
    let begun = try #require(c.resolved(profile: profile, path: .speaking, day: 2))
    try profile.mutate(.speaking) { try $0.begin(begun, variant: .standard, today: day + 1, entitled: false) }
    try profile.closeEvent(.cancelled)
    try c.validateHistory(profile)
    try finishNext(&profile, on: day + 1, c)
    try finishNext(&profile, on: day + 2, c)
    #expect(profile.progress(for: .speaking).completions.last?.challengeID == c.offered(path: .speaking, day: 3, seed: 7)?.id)
}

@Test func anUnstartedPastEventStillHasAQuietWayToCloseOrMoveIt() throws {
    let c = try catalog(), day = try today()
    let plan = try #require(c.eventPlan(situation: .presentation, worry: nil, eventDay: day + 2, today: day))
    var profile = try Profile.startingEvent(timezoneID: "Asia/Shanghai", exerciseSeed: nil, plan: plan, firstStep: nil, curriculum: c, now: now)
    profile.refitEvent(today: day + 15, curriculum: c)
    #expect(profile.eventPhase(today: day + 15) == .after(days: 13))
    try profile.moveEvent(to: day + 20, today: day + 15, curriculum: c)
    #expect(profile.eventPhase(today: day + 15) == .counting(days: 5))
    try profile.closeEvent(.cancelled)
    #expect(profile.eventPhase(today: day + 15) == nil)
    try c.validateHistory(profile)
}

@Test func versionThreeEventAndPersonMigrateTogether() async throws {
    struct V3: Encodable { let version = 3; let profile: Profile }
    let c = try catalog()
    var profile = try planned(.judged, daysLeft: 4, c)
    try profile.setPerson(Person(name: "Sam", goal: "Speak clearly"))
    let folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
    defer { try? FileManager.default.removeItem(at: folder) }
    let url = folder.appendingPathComponent("progress.json")
    let old = try JSONEncoder().encode(V3(profile: profile))
    try old.write(to: url)
    let store = try ProgressStore(url: url, curriculum: c)
    #expect(await store.snapshot() == profile)
    let json = try #require(JSONSerialization.jsonObject(with: Data(contentsOf: url)) as? [String: Any])
    #expect(json["version"] as? Int == 6)
    #expect(try ProgressStore.validateBackup(old, curriculum: c) == profile)
    let archive = try await store.exportBackup()
    #expect(try ProgressStore.validateBackup(archive, curriculum: c) == profile)
}

@Test func aNewPresentationKeepsEarlierEventStepsAndOneAlreadyBegun() throws {
    let c = try catalog(), day = try today()
    var profile = try planned(.questions, daysLeft: 6, c)
    try finishNext(&profile, on: day + 1, c)
    let begun = try #require(c.resolved(profile: profile, path: .speaking, day: 3))
    try profile.mutate(.speaking) { try $0.begin(begun, variant: .standard, today: day + 2, entitled: false) }
    try profile.closeEvent(.cancelled)
    try profile.addEvent(situation: .presentation, worry: .shaking, eventDay: day + 12, today: day + 2, curriculum: c)
    try c.validateHistory(profile)
    #expect(upcoming(profile, c).first == begun.title)
    // Ordinary steps in between, then one more presentation.
    try finishNext(&profile, on: day + 2, c)
    try profile.closeEvent(.better)
    try finishNext(&profile, on: day + 3, c)
    try profile.addEvent(situation: .presentation, worry: nil, eventDay: nil, today: day + 4, curriculum: c)
    try profile.validate(); try c.validateHistory(profile)
    #expect(profile.event?.firstStep == 5)
    var now = day + 4
    while profile.eventStepsLeft > 0 { try finishNext(&profile, on: now, c); now += 1 }
    #expect(c.addedEvent(for: profile, situation: .presentation, worry: nil, eventDay: Int.max, today: Int.min) == nil)
}

// MARK: - Additional situations and returning users

@Test func newEventPacksAreDistinctCompleteAndFitTheDays() throws {
    let c = try catalog(), day = try today()
    let packs: [(PracticeSituation, Path, Int)] = [
        (.presentation, .speaking, 2001), (.interview, .speaking, 2101),
        (.conversation, .social, 2201), (.boundary, .assertiveness, 2301), (.group, .speaking, 2401)
    ]
    var allIDs = Set<Int>()
    for (situation, path, firstID) in packs {
        #expect(c.hasClimb(for: situation))
        var packIDs = Set<Int>()
        for worry in EventWorry.allCases {
            var shorter = Set<Int>()
            for length in 1...13 {
                let plan = try #require(c.eventPlan(situation: situation, worry: worry, eventDay: day + length, today: day, line: "My own first line."))
                #expect(plan.path == path && plan.challengeIDs.first == firstID)
                #expect(plan.challengeIDs.count == min(length, 12))
                #expect(shorter.isSubset(of: plan.challengeIDs))
                if length > 1 { #expect(plan.challengeIDs.contains(firstID + 7)) }
                let steps = try plan.challengeIDs.indices.map { index in
                    try #require(c.eventStep(plan, at: index + 1))
                }
                #expect(steps.first?.say == "My own first line.")
                for step in steps {
                    #expect(step.supports(.gentle) && step.supports(.alternative))
                    #expect(c.contains(step))
                    #expect(c.exercise(path: path, id: step.id)?.id == step.id)
                    for wrong in Path.allCases where wrong != path {
                        #expect(c.exercise(path: wrong, id: step.id) == nil)
                    }
                }
                shorter = Set(plan.challengeIDs)
                packIDs.formUnion(shorter)
            }
        }
        #expect(packIDs == Set(firstID...(firstID + 20)))
        #expect(allIDs.isDisjoint(with: packIDs))
        allIDs.formUnion(packIDs)
        let plan = try #require(c.eventPlan(situation: situation, worry: .questions, eventDay: day + 6, today: day))
        var profile = try started(plan, c)
        try c.validateHistory(profile)
        try profile.moveEvent(to: day + 9, today: day + 1, curriculum: c)
        try c.validateHistory(profile)
        try profile.closeEvent(.cancelled)
        try c.validateHistory(profile)
        #expect(try JSONDecoder().decode(Profile.self, from: JSONEncoder().encode(profile)) == profile)
    }
    #expect(allIDs.count == 105)
}

@Test func returningEventPreservesEarnedAndReservedSlotsAndProtectsOtherPackHistory() throws {
    let c = try catalog(), day = try today()
    var profile = try Profile(timezoneID: "Asia/Shanghai", selectedPath: .social, preference: .standard, exerciseSeed: 7)
    try finishNext(&profile, on: day - 1, c)
    let reserved = try #require(c.resolved(profile: profile, path: .speaking, day: 2))
    try profile.mutate(.speaking) {
        try $0.begin(reserved, variant: .gentle, today: day, entitled: false)
        $0.deferAttempt()
    }
    let prior = profile
    let plan = try #require(c.addedEvent(for: profile, situation: .interview, worry: .forgetting, eventDay: day + 6, today: day))
    #expect(plan.firstStep == 3 && plan.challengeIDs.count == 5)
    try profile.addEvent(situation: .interview, worry: .forgetting, eventDay: day + 6, today: day, curriculum: c)
    #expect(profile.selectedPath == .social && profile.event == plan)
    #expect(profile.progress(for: .speaking) == prior.progress(for: .speaking))
    #expect(profile.eventStepsLeft == 5)
    #expect(c.resolved(profile: profile, path: .speaking, day: 2) == reserved)
    #expect(c.resolved(profile: profile, path: .speaking, day: 3)?.id == 2101)
    try profile.validateTransition(from: prior); try c.validateHistory(profile)
    let withEvent = profile
    #expect(throws: JourneyError.self) {
        try profile.addEvent(situation: .group, worry: nil, eventDay: day + 7, today: day, curriculum: c)
    }
    #expect(profile == withEvent)
    try profile.moveEvent(to: day + 8, today: day, curriculum: c)
    try c.validateHistory(profile)
    #expect(c.resolved(profile: profile, path: .speaking, day: 2) == reserved)
    // Closing before an event step is earned permits a different pack;
    // once an event step exists, changing pack cannot orphan its history.
    var unused = profile
    try unused.closeEvent(.cancelled)
    #expect(c.addedEvent(for: unused, situation: .group, worry: nil, eventDay: nil, today: day) != nil)
    try finishNext(&profile, on: day, c)
    try finishNext(&profile, on: day + 1, c)
    try profile.closeEvent(.cancelled)
    let saved = profile.progress(for: .speaking)
    #expect(c.addedEvent(for: profile, situation: .interview, worry: nil, eventDay: day + 9, today: day + 2) != nil)
    // Another kind of event follows; the interview's finished steps keep their place and words.
    let done = try #require(saved.completions.last)
    let words = c.resolved(profile: profile, path: .speaking, day: 3)
    try profile.addEvent(situation: .group, worry: nil, eventDay: nil, today: day + 2, curriculum: c)
    #expect(profile.progress(for: .speaking) == saved && done.challengeID == 2101)
    #expect(profile.earlierEvents.map(\.situation) == [.interview] && profile.event?.situation == .group)
    #expect(c.resolved(profile: profile, path: .speaking, day: 3) == words)
    #expect(c.resolved(profile: profile, path: .speaking, day: 4)?.id == 2401)
    try profile.validate(); try c.validateHistory(profile)
    // And back again: only the interview steps still to do are offered.
    try finishNext(&profile, on: day + 2, c)
    try profile.closeEvent(.better)
    try profile.addEvent(situation: .interview, worry: nil, eventDay: nil, today: day + 3, curriculum: c)
    #expect(profile.event?.challengeIDs.contains(2101) == false)
    try finishNext(&profile, on: day + 3, c)
    try profile.validate(); try c.validateHistory(profile)
    let back = try JSONDecoder().decode(Profile.self, from: JSONEncoder().encode(profile))
    #expect(back == profile)
    // An event step nobody planned is still refused.
    var damaged = profile
    damaged.earlierEventRecords = nil
    #expect(throws: JourneyError.self) { try c.validateHistory(damaged) }
}

@Test func anotherKindKeepsAStepAlreadyBegun() throws {
    let c = try catalog(), day = try today()
    var profile = try planned(.judged, daysLeft: 6, c)
    let begun = try #require(c.resolved(profile: profile, path: .speaking, day: 2))
    try profile.mutate(.speaking) { try $0.begin(begun, variant: .standard, today: day + 1, entitled: false) }
    try profile.closeEvent(.cancelled)
    try profile.addEvent(situation: .interview, worry: nil, eventDay: day + 9, today: day + 1, curriculum: c)
    #expect(c.resolved(profile: profile, path: .speaking, day: 2) == begun)
    #expect(c.resolved(profile: profile, path: .speaking, day: 3)?.id == 2101)
    try c.validateHistory(profile)
    try finishNext(&profile, on: day + 1, c)
    try finishNext(&profile, on: day + 2, c)
    try c.validateHistory(profile)
}

@Test func eventCapacityKeepsOpeningAndFullRehearsalNearSummit() throws {
    let c = try catalog(), day = try today()
    let plan = try #require(c.eventPlan(situation: .group, worry: .shaking, eventDay: day + 12, today: day, firstStep: 59))
    #expect(plan.challengeIDs == [2401, 2408])
    #expect(plan.lastStep == 60)
}

@Test func curriculumIndexPreservesCandidateAndIdentifierIdentity() throws {
    let c = try catalog()
    var ids = Set<Int>()
    for path in Path.allCases {
        #expect(c.candidates(path: path, day: 0).isEmpty)
        #expect(c.candidates(path: path, day: 61).isEmpty)
        for day in 1...60 {
            let options = c.candidates(path: path, day: day)
            #expect(options.count == 2)
            #expect(options.first == c.challenge(path: path, day: day))
            for item in options {
                #expect(item.day == day && item.path == path)
                #expect(ids.insert(item.id).inserted)
                #expect(c.exercise(path: path, id: item.id) == item)
                #expect(c.contains(item))
                for wrong in Path.allCases where wrong != path {
                    #expect(c.exercise(path: wrong, id: item.id) == nil)
                }
            }
        }
    }
    #expect(ids.count == 360)
}

@Test func catalogLookupTrend() throws {
    let clock = ContinuousClock()
    let start = clock.now
    let c = try catalog()
    let load = start.duration(to: clock.now)
    let paths = Path.allCases
    let lookups = paths.flatMap { path in (1...60).flatMap { day in c.candidates(path: path, day: day) } }
    let events = (try #require(c.eventPlan(situation: .interview, worry: .questions, eventDay: nil, today: today()))).challengeIDs
    let begin = clock.now
    var checksum = 0
    for _ in 0..<200 {
        for item in lookups {
            checksum += c.exercise(path: item.path, id: item.id)?.id ?? 0
            checksum += c.candidates(path: item.path, day: item.day).count
        }
        for id in events { checksum += c.exercise(path: .speaking, id: id)?.id ?? 0 }
    }
    let elapsed = begin.duration(to: clock.now)
    let expected = 200 * (lookups.reduce(0) { $0 + $1.id + 2 } + events.reduce(0, +))
    #expect(checksum == expected)
    print("BOLDSHIFT PERF catalog decode+validation: \(load); \(200 * (lookups.count * 2 + events.count)) indexed lookups: \(elapsed)")
}
