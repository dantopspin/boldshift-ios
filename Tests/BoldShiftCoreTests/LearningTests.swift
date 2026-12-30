import Foundation
import Testing
@testable import BoldShiftCore

private func catalog() throws -> Curriculum {
    let root = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
    return try Curriculum.load(Data(contentsOf: root.appendingPathComponent("Content/content.json")))
}
private let day = 20_000
private func profile(_ path: Path = .social, seed: UInt64 = 7) throws -> Profile {
    try Profile(timezoneID: "Asia/Shanghai", selectedPath: path, preference: .standard, exerciseSeed: seed)
}
private func finish(_ p: inout Profile, _ path: Path = .social, id: Int? = nil, on day: Int, _ c: Curriculum) throws {
    let next = p.progress(for: path).completedCount + 1
    if let id { try p.pickNextExercise(path: path, id: id, curriculum: c) }
    let step = try #require(c.resolved(profile: p, path: path, day: next))
    try p.mutate(path) {
        try $0.begin(step, variant: .standard, today: day, entitled: true)
        try $0.complete(step, today: day, entitled: true)
    }
}
private func climbed(_ path: Path, _ steps: Int, _ c: Curriculum) throws -> Profile {
    var p = try profile(path)
    for index in 0..<steps { try finish(&p, path, on: day - steps + index, c) }
    return p
}

@Test func summitRotationCoversExactlyTheUnusedBankWithoutChangingEarnedProgress() throws {
    let c = try catalog()
    for path in Path.allCases {
        let almost = try climbed(path, 59, c)
        #expect(RehearsalLibrary.summitLibrary(path: path, profile: almost, curriculum: c).isEmpty)
        #expect(RehearsalLibrary.summitPractice(for: almost, today: day, curriculum: c) == nil)
        let earned = try climbed(path, 60, c)
        let before = earned
        let library = RehearsalLibrary.summitLibrary(path: path, profile: earned, curriculum: c)
        #expect(library.count == 60)
        let usedIDs = Set(earned.progress(for: path).completions.map(\.challengeID))
        let bankIDs = Set(library.map(\.id))
        #expect(usedIDs.isDisjoint(with: bankIDs))
        #expect(library.allSatisfy { $0.exercise.path == path && $0.script.steps.count == 1 })
        for item in library {
            #expect(item.script.situation == RehearsalLibrary.situation(for: item.exercise))
            #expect(item.script.steps.first?.prompt == item.exercise.text(for: .alternative))
        }
        let first = try #require(RehearsalLibrary.summitPractice(for: earned, today: day, curriculum: c))
        #expect(first == RehearsalLibrary.summitPractice(for: earned, today: day, curriculum: c))
        let rotation = (day..<(day + library.count)).compactMap {
            RehearsalLibrary.summitPractice(for: earned, today: $0, curriculum: c)?.id
        }
        #expect(rotation.count == library.count)
        #expect(Set(rotation) == bankIDs)
        #expect(first == RehearsalLibrary.summitPractice(for: earned, today: day + library.count, curriculum: c))
        #expect(RehearsalLibrary.summitPractice(for: earned, today: day - 2, curriculum: c) == nil)
        #expect(RehearsalLibrary.summitPractice(for: earned, today: Int.max, curriculum: c) == nil)
        var rehearsal = RehearsalSession(script: first.script)
        try rehearsal.submit(expected: rehearsal.token)
        #expect(rehearsal.phase == .completed)
        #expect(earned == before)
        var switched = earned
        switched.selectedPath = try #require(Path.allCases.first { $0 != path })
        #expect(RehearsalLibrary.summitPractice(for: switched, today: day, curriculum: c) == nil)
    }
}

@Test func summitRotationDefersToPreparationAndRealEvents() throws {
    let c = try catalog()
    var p = try climbed(.social, 60, c)
    let first = RehearsalLibrary.summitPractice(for: p, today: day, curriculum: c)
    #expect(first != nil)
    try p.startPreparation(situation: .interview, worry: nil, length: .seven, today: day, entitled: true, curriculum: c)
    let plan = try #require(p.openRepeat(today: day))
    #expect(RehearsalLibrary.summitPractice(for: p, today: day, curriculum: c) == nil)
    try p.finishRepeatStep(id: plan.id, step: plan.stepIDs[0], today: day, entitled: true)
    #expect(RehearsalLibrary.summitPractice(for: p, today: day, curriculum: c) == nil)
    #expect(RehearsalLibrary.summitLibrary(path: .social, profile: p, curriculum: c).count == 60)
    try p.stopRepeat(id: plan.id, today: day)
    #expect(RehearsalLibrary.summitPractice(for: p, today: day, curriculum: c) == first)

    // An event at the final climb slot is still relevant before and on its day.
    var speaking = try climbed(.speaking, 59, c)
    try speaking.addEvent(situation: .presentation, worry: nil, eventDay: day + 3, today: day, curriculum: c)
    try finish(&speaking, .speaking, on: day, c)
    #expect(speaking.progress(for: .speaking).reachedSummit)
    // Event substitutions leave both bank exercises at that slot available.
    #expect(RehearsalLibrary.summitLibrary(path: .speaking, profile: speaking, curriculum: c).count == 61)
    #expect(RehearsalLibrary.summitPractice(for: speaking, today: day, curriculum: c) == nil)
    #expect(RehearsalLibrary.summitPractice(for: speaking, today: day + 3, curriculum: c) == nil)
    #expect(RehearsalLibrary.summitPractice(for: speaking, today: day + 4, curriculum: c) != nil)
}

@Test func everyExerciseHasASkillAndTeachingCheckpointsHaveLessons() throws {
    let c = try catalog()
    var used = Set<Skill>()
    for path in Path.allCases {
        for step in 1...60 {
            for item in c.candidates(path: path, day: step) {
                used.insert(try #require(item.skill))
                #expect((c.lesson(for: item) != nil) == (step <= 7 || [8, 14, 21].contains(step)), "\(item.id)")
            }
        }
    }
    for climb in try #require(c.eventClimbs).values { for step in climb.all { used.insert(try #require(step.skill)) } }
    #expect(used == Set(Skill.allCases) && c.lessons?.count == 60)
}

@Test func theLineComesWithTheStepAndChangesNothingElse() throws {
    let c = try catalog()
    var p = try climbed(.social, 5, c)
    let step = try #require(c.exercise(path: .social, id: 6)), before = p.progress(for: .social)
    #expect(c.chosenLine(for: step, profile: p) == nil)
    try p.chooseLine(0, for: step, curriculum: c)
    try p.chooseLine(1, for: step, curriculum: c)
    #expect(c.chosenLine(for: step, profile: p) == "“Hmm, not sure yet…”")
    #expect(p.progress(for: .social) == before)
    #expect(throws: JourneyError.self) { try p.chooseLine(3, for: step, curriculum: c) }
    let later = try #require(c.exercise(path: .social, id: 26))
    #expect(throws: JourneyError.self) { try p.chooseLine(0, for: later, curriculum: c) }
    try p.validate()
    #expect(try JSONDecoder().decode(Profile.self, from: JSONEncoder().encode(p)) == p)
    // It comes back on the same skill, once that step is done.
    #expect(c.recall(for: later, profile: p) == nil)
    try finish(&p, id: 6, on: day, c)
    #expect(c.recall(for: later, profile: p) == LessonRecall(idea: "A short pause usually looks like thinking", step: 6, path: .social))
    let other = try #require(c.exercise(path: .social, id: 19))
    #expect(c.recall(for: other, profile: p) == nil)
}

@Test func damagedLessonLinesAreRefused() throws {
    var p = try profile()
    for lines in [["x": 0], ["6": 3], ["6": -1], ["-6": 0]] {
        p.chosenLines = lines
        #expect(throws: JourneyError.self) { try p.validate() }
    }
}

@Test func pipPicksTheSkillPractisedLeast() throws {
    let c = try catalog()
    for seed in UInt64(1)...12 {
        var p = try profile(seed: seed)
        // Nothing to go on yet: the seed decides, and no reason is given.
        let first = try #require(c.resolved(profile: p, path: .social, day: 1))
        #expect(first == c.offered(path: .social, day: 1, seed: seed) && c.pickReason(for: first, profile: p) == nil)
        try finish(&p, id: 1, on: day, c)
        // Settling in was just done; Small exchanges is new.
        let second = try #require(c.resolved(profile: p, path: .social, day: 2))
        #expect(second.id == 2 && c.pickReason(for: second, profile: p) == .newSkill(.exchanges))
        // Looking again, or a rating, never changes the step they've seen.
        try p.mutate(.social) { try $0.rate(challengeID: 1, rating: .hard) }
        #expect(c.resolved(profile: p, path: .social, day: 2) == second)
        // Their own choice wins, without a reason from Pip.
        try p.pickNextExercise(path: .social, id: 1002, curriculum: c)
        let chosen = try #require(c.resolved(profile: p, path: .social, day: 2))
        #expect(chosen.id == 1002 && c.pickReason(for: chosen, profile: p) == nil)
        try finish(&p, on: day + 1, c)
        try c.validateHistory(p)
    }
    var p = try profile()
    for (offset, id) in [1, 2, 3, 1004].enumerated() { try finish(&p, id: id, on: day + offset, c) }
    // Both of step 6 practise the same thing, so there is nothing to explain.
    try finish(&p, id: 5, on: day + 4, c)
    #expect(c.pickReason(for: try #require(c.resolved(profile: p, path: .social, day: 6)), profile: p) == nil)
}

@Test func aSkillNotPractisedForLongerIsNamedWithItsStep() throws {
    let c = try catalog()
    var p = try profile()
    for (offset, id) in [1001, 2, 3, 4, 5, 6, 7, 8, 9, 10].enumerated() { try finish(&p, id: id, on: day + offset, c) }
    // Step 11: looking around a shop (settling, step 4) or hello at the counter (exchanges, step 3).
    let next = try #require(c.resolved(profile: p, path: .social, day: 11))
    // Coverage beats recency when one of the skills has been practised less.
    #expect(next.id == 11 && c.pickReason(for: next, profile: p) == .lessPractised(.settling, count: 1))
}

@Test func skillsAreCountedOnceInTheirOwnDays() throws {
    let c = try catalog()
    var p = try profile()
    for (offset, id) in [1, 2, 3].enumerated() { try finish(&p, id: id, on: day + offset * 20, c) }
    try finish(&p, .speaking, id: 101, on: day + 40, c)
    #expect(c.skillsPractised(p, today: day + 40).map(\.skill) == [.exchanges, .clearly, .settling])
    #expect(c.timesPractised(.exchanges, profile: p) == 2)
    // Thirty days, today included. A day ahead of the clock isn't counted.
    #expect(Set(c.skillsPractised(p, today: day + 40, days: 30).map(\.skill)) == [.exchanges, .clearly])
    #expect(c.skillsPractised(p, today: day + 29, days: 30).map(\.count) == [1, 1])
    #expect(c.skillsPractised(p, today: day + 30, days: 30).map(\.skill) == [.exchanges])
    #expect(c.skillsPractised(p, today: day - 1).isEmpty && c.skillsPractised(p, today: .max).isEmpty)
}

@Test func theMonthCountsStepsAndComparesOnlyWholeMonths() throws {
    let c = try catalog()
    var p = try profile()
    #expect(c.practiceMonth(p, today: day) == PracticeMonth(skills: [], interaction: 0, inPrivate: 0, preparation: 0, general: 0, before: nil))
    try finish(&p, id: 1, on: day, c)
    try finish(&p, id: 2, on: day + 29, c)
    let third = try #require(c.resolved(profile: p, path: .social, day: 3))
    try p.mutate(.social) {
        try $0.begin(third, variant: .alternative, today: day + 30, entitled: false)
        try $0.complete(third, today: day + 30, entitled: false)
    }
    // Day one has just left the window, and one day isn't a month to compare with.
    let early = c.practiceMonth(p, today: day + 30)
    #expect(early.interaction == 1 && early.inPrivate == 1 && early.preparation == 0 && early.general == 0 && early.steps == 2 && early.before == nil)
    #expect(c.practiceMonth(p, today: day + 58).before == nil)
    #expect(c.practiceMonth(p, today: day + 59).before == 2)
    // A month without steps is a zero and nothing more.
    let quiet = c.practiceMonth(p, today: day + 89)
    #expect(quiet.skills.isEmpty && quiet.steps == 0 && quiet.before == 1)
    #expect(c.practiceMonth(p, today: .max).steps == 0)
}

@Test func startingLaterKeepsTheVersionForThatStepOnly() async throws {
    let c = try catalog()
    let blank = try profile(), preview = try #require(c.resolved(profile: blank, path: .social, day: 1))
    func start(_ planned: Variant?) throws -> Profile {
        try Profile.startingJourney(timezoneID: "Asia/Shanghai", selectedPath: .social, preference: .standard, preferredSituation: nil,
                                    exerciseSeed: 7, preview: preview, variant: nil, plannedVariant: planned, curriculum: c, now: .now)
    }
    let p = try start(.gentle)
    #expect(p.plannedVariant(for: preview) == .gentle && p.progress(for: .social).attempt == nil)
    #expect(p.plannedVariant(for: try #require(c.challenge(path: .social, day: 2))) == nil)
    #expect(try start(nil).plannedVariant(for: preview) == nil)
    // Kept in the file and in a backup.
    let folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    defer { try? FileManager.default.removeItem(at: folder) }
    let url = folder.appendingPathComponent("progress.json")
    _ = try ProgressStore(url: url, initial: p, curriculum: c)
    let reopened = try ProgressStore(url: url, curriculum: c), copy = try await reopened.exportBackup()
    #expect(await reopened.snapshot().plannedVariant(for: preview) == .gentle)
    #expect(try ProgressStore.validateBackup(copy, curriculum: c).plannedVariant(for: preview) == .gentle)
}

// MARK: - Repeat plans

@Test func anEventCanBePractisedAgainWithoutASecondAward() throws {
    let c = try catalog()
    var p = try profile(.speaking)
    try p.addEvent(situation: .interview, worry: nil, eventDay: nil, today: day, curriculum: c)
    // While the climb still has steps for it, those come first.
    #expect(c.repeatPlan(for: p, situation: .interview, worry: nil, eventDay: nil, today: day) == nil)
    var now = day
    while p.eventStepsLeft > 0 { try finish(&p, .speaking, on: now, c); now += 1 }
    try p.closeEvent(.better)
    let earned = p.paths, sparks = p.sparks(for: .speaking)
    #expect(throws: JourneyError.locked) {
        try p.startRepeat(situation: .interview, worry: nil, eventDay: now + 3, today: now, entitled: false, curriculum: c)
    }
    try p.startRepeat(situation: .interview, worry: nil, eventDay: now + 3, today: now, entitled: true, curriculum: c)
    let plan = try #require(p.openRepeat(today: now))
    #expect(plan.stepIDs.count == 3 && plan.stepIDs.first == 2101)
    // One at a time.
    #expect(c.repeatPlan(for: p, situation: .interview, worry: nil, eventDay: nil, today: now) == nil)
    let step = try #require(c.nextStep(of: plan))
    #expect(step.id == 2101 && step.day == 1 && step.say?.isEmpty == false)
    try p.finishRepeatStep(id: plan.id, step: step.id, today: now, entitled: true)
    // A second tap and a second step on one day are both refused.
    #expect(throws: JourneyError.self) { try p.finishRepeatStep(id: plan.id, step: step.id, today: now, entitled: true) }
    #expect(throws: JourneyError.alreadyCompletedToday) { try p.finishRepeatStep(id: plan.id, step: plan.stepIDs[1], today: now, entitled: true) }
    #expect(throws: JourneyError.locked) { try p.finishRepeatStep(id: plan.id, step: plan.stepIDs[1], today: now + 1, entitled: false) }
    #expect(p.paths == earned && p.sparks(for: .speaking) == sparks)
    let recap = c.practiceMonth(p, today: now)
    #expect(recap.interaction == 0 && recap.preparation == p.progress(for: .speaking).completedCount + 1 && recap.steps == recap.preparation)
    #expect(p.daysInARow(today: now) >= 1)
    try p.validate(); try c.validateHistory(p)
    #expect(try JSONDecoder().decode(Profile.self, from: JSONEncoder().encode(p)) == p)
    // Past its day it closes by itself; stopping needs no Pro.
    #expect(p.openRepeat(today: now + 3) != nil && p.openRepeat(today: now + 4) == nil)
    try p.stopRepeat(id: plan.id, today: now + 1)
    #expect(p.openRepeat(today: now + 1) == nil && p.repeatPlans.count == 1)
    #expect(c.repeatPlan(for: p, situation: .interview, worry: .judged, eventDay: nil, today: now + 1)?.stepIDs.count == 9)
}

@Test func theSummitStillHasPlansToOffer() throws {
    let c = try catalog()
    var p = try climbed(.speaking, 60, c)
    for situation in [PracticeSituation.presentation, .interview, .group] {
        let plan = try #require(c.repeatPlan(for: p, situation: situation, worry: nil, eventDay: nil, today: day))
        #expect(plan.stepIDs.count == 9)
    }
    #expect(c.repeatPlan(for: p, situation: .conversation, worry: nil, eventDay: nil, today: day) == nil)
    #expect(c.repeatPlan(for: p, situation: .call, worry: nil, eventDay: nil, today: day) == nil)
    #expect(c.repeatPlan(for: p, situation: .group, worry: nil, eventDay: day - 1, today: day) == nil)
    try p.startRepeat(situation: .group, worry: nil, eventDay: day, today: day, entitled: true, curriculum: c)
    let id = try #require(p.openRepeat(today: day)?.id)
    try p.finishRepeatStep(id: id, step: 2401, today: day, entitled: true)
    #expect(p.openRepeat(today: day) == nil && p.progress(for: .speaking).completedCount == 60)
}

@Test func damagedRepeatPlansAreRefused() throws {
    let c = try catalog()
    var p = try climbed(.speaking, 60, c)
    try p.startRepeat(situation: .group, worry: nil, eventDay: nil, today: day, entitled: true, curriculum: c)
    let good = p
    p.repeatPlanRecords?[0].doneDays = [day + 1, day + 1]
    #expect(throws: JourneyError.self) { try p.validate() }
    p = good
    p.repeatPlanRecords?[0].doneDays = [day - 1]
    #expect(throws: JourneyError.self) { try p.validate() }
    p = good
    p.repeatPlanRecords = good.repeatPlans + good.repeatPlans
    #expect(throws: JourneyError.self) { try p.validate() }
}

@Test func filesFromBeforeSkillsOpenAndKeepEverything() async throws {
    struct Old: Encodable { let version = 4; let profile: Profile }
    let c = try catalog(), p = try climbed(.social, 5, c)
    let folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
    defer { try? FileManager.default.removeItem(at: folder) }
    let url = folder.appendingPathComponent("progress.json"), old = try JSONEncoder().encode(Old(profile: p))
    try old.write(to: url)
    let store = try ProgressStore(url: url, curriculum: c)
    #expect(await store.snapshot() == p)
    #expect(try ProgressStore.validateBackup(old, curriculum: c) == p)
    let saved = try #require(JSONSerialization.jsonObject(with: Data(contentsOf: url)) as? [String: Any])
    #expect(saved["version"] as? Int == 6)
    let step = try #require(c.resolved(profile: p, path: .social, day: 6))
    try await store.transaction { try $0.chooseLine(2, for: step, curriculum: c) }
    let again = await (try ProgressStore(url: url, curriculum: c)).snapshot()
    #expect(c.chosenLine(for: step, profile: again) != nil)
    #expect(try ProgressStore.validateBackup(await store.exportBackup(), curriculum: c) == again)
}

@Test func goalChangesTheSuggestionButNeverAnExplicitChoice() throws {
    let c = try catalog()
    var p = try profile(seed: 41)
    try finish(&p, id: 1001, on: day, c)
    let original = try #require(c.resolved(profile: p, path: .social, day: 2))
    #expect(original.id == 1002)
    p.preferredSituation = .conversation
    let suggested = try #require(c.resolved(profile: p, path: .social, day: 2))
    #expect(suggested.id == 2 && c.pickReason(for: suggested, profile: p) == .goal(.exchanges, .conversation))
    try p.pickNextExercise(path: .social, id: original.id, curriculum: c)
    #expect(c.resolved(profile: p, path: .social, day: 2)?.id == original.id)
    p.preferredSituation = .boundary
    let restored = try JSONDecoder().decode(Profile.self, from: JSONEncoder().encode(p))
    #expect(c.resolved(profile: restored, path: .social, day: 2)?.id == original.id)
    #expect(c.pickReason(for: original, profile: restored) == nil)
    try p.swapNextExercise(path: .social, curriculum: c)
    #expect(c.resolved(profile: p, path: .social, day: 2)?.id == 2)
    try c.validateHistory(p)
}

@Test func olderExplicitSwapStillRefersToTheOriginalRanker() throws {
    let c = try catalog()
    var p = try profile(seed: 41)
    try finish(&p, id: 1001, on: day, c)
    p.preferredSituation = .conversation
    let data = try JSONEncoder().encode(p)
    var v5 = try #require(JSONSerialization.jsonObject(with: data) as? [String: Any])
    v5["swappedDays"] = [Path.social.rawValue: 2]
    let older = try JSONDecoder().decode(Profile.self, from: JSONSerialization.data(withJSONObject: v5))
    #expect(c.resolved(profile: older, path: .social, day: 2)?.id == 2)
    #expect(c.pickReason(for: try #require(c.resolved(profile: older, path: .social, day: 2)), profile: older) == nil)
    v5.removeValue(forKey: "swappedDays")
    v5["pickedDays"] = [Path.social.rawValue: 2]
    let pickedBase = try JSONDecoder().decode(Profile.self, from: JSONSerialization.data(withJSONObject: v5))
    #expect(c.resolved(profile: pickedBase, path: .social, day: 2)?.id == 1002)
}

@Test func contextsAreIndependentOfDifficultyAndCountEventPreparation() throws {
    let c = try catalog()
    #expect(c.practiceContexts?.count == 465)
    #expect(c.practiceContext(for: 2, variant: .standard) == .interaction)
    #expect(c.practiceContext(for: 2, variant: .gentle) == .interaction)
    #expect(c.practiceContext(for: 8, variant: .alternative) == .privatePractice)
    #expect(c.practiceContext(for: 2101, variant: .standard) == .preparation)
    #expect(c.practiceContext(for: 99999, variant: .standard) == .general)
    var p = try profile(.speaking)
    try p.addEvent(situation: .interview, worry: nil, eventDay: nil, today: day, curriculum: c)
    try finish(&p, .speaking, on: day, c)
    let month = c.practiceMonth(p, today: day)
    #expect(month.preparation == 1 && month.interaction == 0 && month.inPrivate == 0 && month.general == 0)
    #expect(c.skillsPractised(p, today: day, days: 0).isEmpty)
}

@Test func catalogValidationRejectsForeignRepeatSteps() throws {
    let c = try catalog()
    var p = try profile(.speaking)
    for id in [1, 99999, 2401] {
        p.repeatPlanRecords = [RepeatPlan(id: UUID(), situation: .interview, eventDay: day + 2, createdDay: day, stepIDs: [id])]
        try p.validate()
        #expect(throws: JourneyError.invalidState) { try c.validateHistory(p) }
    }
    p.repeatPlanRecords = nil
    p.repeatPlanRecords = [RepeatPlan(id: UUID(), situation: .interview, eventDay: day - 1, createdDay: day, stepIDs: [2101])]
    #expect(throws: JourneyError.invalidState) { try p.validate() }
    var valid = RepeatPlan(id: UUID(), situation: .interview, eventDay: day + 1, createdDay: day, stepIDs: [2101, 2102])
    valid.doneDays = [day + 2]
    p.repeatPlanRecords = [valid]
    #expect(throws: JourneyError.invalidState) { try p.validate() }
}

@Test func welcomePriceDoesNotFollowAHardRatingOrARepeatEventDay() throws {
    let c = try catalog(), offer = WelcomeOffer(shown: 0, lastDay: nil)
    var p = try profile()
    try finish(&p, id: 1, on: day, c)
    try p.mutate(.social) { try $0.rate(challengeID: 1, rating: .hard) }
    #expect(!offer.canShow(to: p, today: day))
    #expect(offer.canShow(to: p, today: day + 1))
    var event = try climbed(.speaking, 60, c)
    try event.startRepeat(situation: .interview, worry: nil, eventDay: day, today: day, entitled: true, curriculum: c)
    let plan = try #require(event.openRepeat(today: day))
    #expect(!offer.canShow(to: event, today: day))
    try event.finishRepeatStep(id: plan.id, step: plan.stepIDs[0], today: day, entitled: true)
    #expect(!offer.canShow(to: event, today: day))
    #expect(offer.canShow(to: event, today: day + 1))
}

@Test func lessonReviewIncludesOnlyFinishedValidChoicesAcrossPaths() throws {
    let curriculum = try catalog()
    var profile = try Profile(timezoneID: "Asia/Aqtobe", selectedPath: .social, preference: .standard)
    let first = try #require(curriculum.challenge(path: .social, day: 1))
    let second = try #require(curriculum.challenge(path: .social, day: 2))
    let other = try #require(curriculum.challenge(path: .speaking, day: 1))
    try profile.chooseLine(1, for: first, curriculum: curriculum)
    try profile.chooseLine(0, for: second, curriculum: curriculum)
    try profile.chooseLine(2, for: other, curriculum: curriculum)
    #expect(curriculum.earnedLessons(profile: profile, today: 10).isEmpty)
    try profile.mutate(.social) {
        try $0.begin(first, variant: .standard, today: 10, entitled: false)
        _ = try $0.complete(first, today: 10, entitled: false)
    }
    try profile.mutate(.speaking) {
        try $0.begin(other, variant: .gentle, today: 11, entitled: false)
        _ = try $0.complete(other, today: 11, entitled: false)
    }
    let before = profile
    #expect(curriculum.earnedLessons(profile: profile, today: 9).isEmpty)
    #expect(curriculum.suggestedLessonReview(profile: profile, today: 11) == nil)
    let earned = curriculum.earnedLessons(profile: profile, today: 11)
    #expect(earned.map(\.id) == [other.id, first.id])
    #expect(earned.map(\.step) == [1, 1])
    #expect(earned.last?.choice.text == curriculum.chosenLine(for: first, profile: profile))
    #expect(curriculum.suggestedLessonReview(profile: profile, today: 12)?.id == first.id)
    #expect(curriculum.suggestedLessonReview(profile: profile, today: 13)?.id == first.id)
    #expect(curriculum.earnedLessons(profile: profile, today: Int.max).isEmpty)
    #expect(curriculum.suggestedLessonReview(profile: profile, today: Int.min) == nil)
    #expect(profile == before)
    // Invalid old or malformed choice records are not surfaced.
    profile.chosenLines?[String(first.id)] = 99
    #expect(curriculum.earnedLessons(profile: profile, today: 13).map(\.id) == [other.id])
    profile.chosenLines = nil
    #expect(curriculum.earnedLessons(profile: profile, today: 13).isEmpty)
}

@Test func lessonReviewRotatesAndFallsBackWithoutChangingEarnedHistory() throws {
    let curriculum = try catalog()
    var profile = try Profile(timezoneID: "Asia/Aqtobe", selectedPath: .assertiveness, preference: .standard)
    for (offset, day) in [10, 11].enumerated() {
        let challenge = try #require(curriculum.challenge(path: .social, day: offset + 1))
        try profile.chooseLine(0, for: challenge, curriculum: curriculum)
        try profile.mutate(.social) {
            try $0.begin(challenge, variant: .standard, today: day, entitled: false)
            _ = try $0.complete(challenge, today: day, entitled: false)
        }
    }
    let before = profile
    let a = try #require(curriculum.suggestedLessonReview(profile: profile, today: 13))
    let b = try #require(curriculum.suggestedLessonReview(profile: profile, today: 14))
    #expect(a.path == .social)
    #expect(b.path == .social)
    #expect(a.id != b.id)
    #expect(curriculum.suggestedLessonReview(profile: profile, today: 13) == a)
    #expect(curriculum.earnedLessons(profile: profile, today: 14).count == 2)
    #expect(profile == before)
}

// MARK: - Flexible preparation programs

@Test func preparationProgramsAreDeterministicAndMatchEveryPreview() throws {
    let c = try catalog(), p = try profile()
    let situations: [PracticeSituation] = [.presentation, .interview, .group, .conversation, .boundary]
    let focuses: [EventWorry?] = [nil] + EventWorry.allCases.map { Optional.some($0) }
    let id = UUID()
    for situation in situations {
        for length in PreparationLength.allCases {
            for focus in focuses {
                let plan = try #require(c.preparationPlan(for: p, situation: situation, worry: focus,
                                                          length: length, today: day, id: id))
                #expect(plan == c.preparationPlan(for: p, situation: situation, worry: focus,
                                                  length: length, today: day, id: id))
                #expect(plan.programLength == length && plan.eventDay == nil && plan.isOpen(today: day + 100))
                #expect(plan.stepIDs.count == length.rawValue && Set(plan.stepIDs).count == length.rawValue)
                let steps = c.preparationSteps(of: plan)
                #expect(steps.map(\.id) == plan.stepIDs)
                #expect(steps.map(\.day) == Array(1...length.rawValue))
                #expect(steps.allSatisfy { $0.supports(.alternative) && $0.supports(.gentle) })
                #expect(c.nextStep(of: plan) == steps.first)
                if let focus, let authored = c.eventClimbs?[situation.rawValue]?.worries[focus.rawValue] {
                    #expect(!Set(authored.map(\.id)).isDisjoint(with: plan.stepIDs))
                    if length == .fourteen { #expect(Set(authored.map(\.id)).isSubset(of: Set(plan.stepIDs))) }
                }
            }
        }
    }
    #expect(c.preparationPlan(for: p, situation: .call, worry: nil, length: .seven, today: day) == nil)
    #expect(c.preparationPlan(for: p, situation: .interview, worry: nil, length: .seven, today: Int.max) == nil)
}

@Test func programsCanStartBeforeTheSummitAndResumeWithoutLosingOrAwardingProgress() throws {
    let c = try catalog()
    var p = try profile()
    try p.addEvent(situation: .presentation, worry: .questions, eventDay: day + 8, today: day, curriculum: c)
    let earned = p.paths, originalEvent = p.event, sparks = p.sparks(for: .social)
    #expect(throws: JourneyError.locked) {
        try p.startPreparation(situation: .conversation, worry: .judged, length: .fourteen,
                               today: day, entitled: false, curriculum: c)
    }
    try p.startPreparation(situation: .conversation, worry: .judged, length: .fourteen,
                           today: day, entitled: true, curriculum: c)
    let plan = try #require(p.openRepeat(today: day))
    #expect(p.event == originalEvent && p.paths == earned && p.selectedPath == .social)
    #expect(c.preparationPlan(for: p, situation: .group, worry: nil, length: .seven, today: day) == nil)
    #expect(c.preparationPlan(for: p, situation: .group, worry: nil, length: .seven, today: day - 1) == nil)
    try p.finishRepeatStep(id: plan.id, step: plan.stepIDs[0], today: day, entitled: true)
    #expect(throws: JourneyError.alreadyCompletedToday) {
        try p.finishRepeatStep(id: plan.id, step: plan.stepIDs[1], today: day, entitled: true)
    }
    #expect(throws: JourneyError.locked) {
        try p.finishRepeatStep(id: plan.id, step: plan.stepIDs[1], today: day + 21, entitled: false)
    }
    for (index, id) in plan.stepIDs.dropFirst().enumerated() {
        let today = day + 21 + index * 2
        let active = try #require(p.openRepeat(today: today))
        #expect(c.nextStep(of: active)?.id == id)
        try p.finishRepeatStep(id: plan.id, step: id, today: today, entitled: true)
    }
    #expect(p.openRepeat(today: day + 60) == nil)
    #expect(p.repeatPlans.first?.doneDays.count == 14)
    #expect(p.paths == earned && p.sparks(for: .social) == sparks && p.event == originalEvent)
    #expect(c.practiceMonth(p, today: day + 45).preparation == 13)
    let previous = p
    try p.startPreparation(situation: .conversation, worry: nil, length: .seven,
                           today: day + 61, entitled: true, curriculum: c)
    let second = try #require(p.openRepeat(today: day + 61))
    #expect(second.id != plan.id && second.doneDays.isEmpty)
    try p.stopRepeat(id: second.id, today: day + 61)
    #expect(p.repeatPlans.first == previous.repeatPlans.first && p.repeatPlans.count == 2)
    try p.validate()
    try p.validateTransition(from: previous)
    try c.validateHistory(p)
    #expect(try JSONDecoder().decode(Profile.self, from: JSONEncoder().encode(p)) == p)
}

@Test func programHistoryRejectsForeignIDsAndUnwantedMutation() throws {
    let c = try catalog()
    var p = try profile()
    try p.startPreparation(situation: .interview, worry: .questions, length: .seven,
                           today: day, entitled: true, curriculum: c)
    let old = p, run = try #require(p.openRepeat(today: day))
    try p.finishRepeatStep(id: run.id, step: run.stepIDs[0], today: day, entitled: true)
    try p.validateTransition(from: old)
    let earned = p
    p.repeatPlanRecords?[0].doneDays = []
    #expect(throws: JourneyError.invalidState) { try p.validateTransition(from: earned) }
    p = earned
    p.repeatPlanRecords = nil
    #expect(throws: JourneyError.invalidState) { try p.validateTransition(from: earned) }
    p = earned
    p.repeatPlanRecords?[0].programLength = .fourteen
    #expect(throws: JourneyError.invalidState) { try p.validate() }
    let ids = Array(run.stepIDs.dropLast()) + [2001]
    let foreign = RepeatPlan(id: run.id, situation: .interview, eventDay: nil, createdDay: day,
                             stepIDs: ids, programLength: .seven)
    p.repeatPlanRecords = [foreign]
    #expect(c.preparationSteps(of: foreign).isEmpty)
    #expect(throws: JourneyError.invalidState) { try c.validateHistory(p) }
}

@Test func completedPreparationHistoryUsesOnlyEarnedIDsAndCivilDays() throws {
    let c = try catalog()
    var p = try profile()
    try p.startPreparation(situation: .interview, worry: .questions, length: .fourteen,
                           today: day, entitled: true, curriculum: c)
    let run = try #require(p.openRepeat(today: day))
    let preview = c.preparationSteps(of: run)
    #expect(c.completedPractices(of: run).isEmpty)
    try p.finishRepeatStep(id: run.id, step: run.stepIDs[0], today: day, entitled: true)
    try p.finishRepeatStep(id: run.id, step: run.stepIDs[1], today: day + 5, entitled: true)
    let earned = p
    // Stale, duplicate, locked and incorrect completions do not change history.
    #expect(throws: JourneyError.unavailable) {
        try p.finishRepeatStep(id: run.id, step: run.stepIDs[0], today: day + 6, entitled: true)
    }
    #expect(throws: JourneyError.alreadyCompletedToday) {
        try p.finishRepeatStep(id: run.id, step: run.stepIDs[2], today: day + 5, entitled: true)
    }
    #expect(throws: JourneyError.locked) {
        try p.finishRepeatStep(id: run.id, step: run.stepIDs[2], today: day + 6, entitled: false)
    }
    #expect(p == earned)
    try p.stopRepeat(id: run.id, today: day + 6)
    let saved = try #require(p.repeatPlans.first)
    let records = c.completedPractices(of: saved)
    #expect(records.map(\.number) == [1, 2])
    #expect(records.map(\.id) == Array(run.stepIDs.prefix(2)))
    #expect(records.map(\.dayOrdinal) == [day, day + 5])
    #expect(records.map(\.title) == preview.prefix(2).map(\.title))
    #expect(records.map(\.skill) == preview.prefix(2).map(\.skill))
    #expect(p.paths == earned.paths)
    let roundTrip = try JSONDecoder().decode(Profile.self, from: JSONEncoder().encode(p))
    let restored = try #require(roundTrip.repeatPlans.first)
    #expect(c.completedPractices(of: restored) == records)

    // A malformed catalog association must not expose partial or unrelated history.
    let foreign = RepeatPlan(id: run.id, situation: .presentation, eventDay: nil,
                             createdDay: day, stepIDs: run.stepIDs, doneDays: [day],
                             programLength: .fourteen)
    #expect(c.completedPractices(of: foreign).isEmpty)
    let legacy = RepeatPlan(id: UUID(), situation: .interview, eventDay: day + 3,
                            createdDay: day, stepIDs: Array(run.stepIDs.prefix(2)), doneDays: [day])
    #expect(c.completedPractices(of: legacy).map(\.id) == [run.stepIDs[0]])
}

@Test func v5ArchiveMigratesAndV6ProgramsRoundTrip() async throws {
    struct V5: Encodable { let version = 5; let profile: Profile }
    let c = try catalog(), p = try climbed(.speaking, 60, c)
    var prior = p
    try prior.startRepeat(situation: .interview, worry: nil, eventDay: day + 2, today: day, entitled: true, curriculum: c)
    let legacy = try #require(prior.openRepeat(today: day))
    try prior.finishRepeatStep(id: legacy.id, step: legacy.stepIDs[0], today: day, entitled: true)
    let folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
    defer { try? FileManager.default.removeItem(at: folder) }
    let url = folder.appendingPathComponent("progress.json")
    let old = try JSONEncoder().encode(V5(profile: prior))
    try old.write(to: url)
    let store = try ProgressStore(url: url, curriculum: c)
    #expect(await store.snapshot() == prior)
    let saved = try #require(JSONSerialization.jsonObject(with: Data(contentsOf: url)) as? [String: Any])
    #expect(saved["version"] as? Int == 6)
    try await store.transaction {
        try $0.startPreparation(situation: .interview, worry: .questions, length: .fourteen,
                                today: day + 3, entitled: true, curriculum: c)
    }
    let expected = await store.snapshot()
    #expect(expected.repeatPlans.first?.programLength == nil)
    #expect(expected.repeatPlans.last?.programLength == .fourteen)
    #expect(try ProgressStore.validateBackup(await store.exportBackup(), curriculum: c) == expected)
    #expect(await (try ProgressStore(url: url, curriculum: c)).snapshot() == expected)
    #expect(throws: JourneyError.invalidState) {
        try ProgressStore.validateBackup(JSONEncoder().encode(V5(profile: expected)), curriculum: c)
    }
}

/// A lesson can be rewritten or removed later. What someone picked in it must never cost them their progress.
@Test func anOutdatedLessonChoiceOrVersionStillOpens() async throws {
    let c = try catalog(), url = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        .appendingPathComponent("progress.json")
    defer { try? FileManager.default.removeItem(at: url.deletingLastPathComponent()) }
    var p = try profile(.social)
    try finish(&p, .social, on: day, c)
    p.chosenLines = ["99999": 0]
    p.plannedVersion = Profile.PlannedVersion(challengeID: 99999, variant: .gentle)
    _ = try ProgressStore(url: url, initial: p, curriculum: c)
    let opened = await (try ProgressStore(url: url, curriculum: c)).snapshot()
    #expect(opened.progress(for: .social).completedCount == 1)
    #expect(c.earnedLessons(profile: opened, today: day).isEmpty)
    let next = try #require(c.resolved(profile: opened, path: .social, day: 2))
    #expect(c.chosenLine(for: next, profile: opened) == nil && opened.plannedVariant(for: next) == nil)
}

/// A program has no end date, so it must never stand in the way of a real event.
@Test func aRealEventCanBeAddedWhileAProgramRuns() throws {
    let c = try catalog()
    var p = try profile(.social)
    try p.startPreparation(situation: .interview, worry: nil, length: .fourteen, today: day, entitled: true, curriculum: c)
    for situation in [PracticeSituation.interview, .presentation] {
        var own = p
        try own.addEvent(situation: situation, worry: nil, eventDay: day + 6, today: day, curriculum: c)
        let event = try #require(own.event)
        #expect(event.situation == situation && own.stepsLeft(in: event) > 0)
        #expect(own.openRepeat(today: day)?.id == p.openRepeat(today: day)?.id)
    }
}

/// Named once, on the day after a step, and only when that step is really open to them.
@Test func aReminderNamesTheNextStepOnItsDayOnly() throws {
    let c = try catalog()
    var p = try profile(.social)
    #expect(c.namedStep(for: p, today: day, entitled: false) == nil)
    try finish(&p, .social, on: day, c)
    let next = try #require(c.resolved(profile: p, path: .social, day: 2))
    #expect(c.namedStep(for: p, today: day, entitled: false) == NamedStep(title: next.title, picked: false, day: day + 1))
    let other = try #require(c.otherExercise(profile: p, path: .social))
    try p.pickNextExercise(path: .social, id: other.id, curriculum: c)
    let picked = NamedStep(title: other.title, picked: true, day: day + 1)
    #expect(c.namedStep(for: p, today: day, entitled: false) == picked)
    #expect(c.namedStep(for: p, today: day + 1, entitled: false) == picked)
    #expect(c.namedStep(for: p, today: day + 2, entitled: false) == nil)
    #expect(c.namedStep(for: p, today: day - 1, entitled: false) == nil)

    // On the day of their event the climb has its own words.
    var event = p
    try event.addEvent(situation: .interview, worry: nil, eventDay: day + 1, today: day, curriculum: c)
    #expect(c.namedStep(for: event, today: day, entitled: false) == nil)

    // After the free steps it's named only with Pro.
    for offset in 1...6 { try finish(&p, .social, on: day + offset, c) }
    #expect(c.namedStep(for: p, today: day + 6, entitled: false) == nil)
    #expect(c.namedStep(for: p, today: day + 6, entitled: true)?.day == day + 7)
}

@Test func theNamedReminderIsTheOneOnTheJourneysOwnDay() throws {
    let zone = "Asia/Tashkent", policy = try DayPolicy(timezoneID: zone)
    let dates = try (0..<14).map { try policy.date(for: day + $0) }
    #expect(NamedStep(title: "Ask where something is", picked: true, day: day + 1).index(in: dates, timezoneID: zone) == 1)
    #expect(NamedStep(title: "Ask where something is", picked: true, day: day - 1).index(in: dates, timezoneID: zone) == nil)
    // Travelling: 23:00 in New York on one day is already the next day at home.
    var away = Calendar(identifier: .gregorian)
    away.timeZone = try #require(TimeZone(identifier: "America/New_York"))
    let late = try #require(away.date(from: DateComponents(year: 2026, month: 12, day: 29, hour: 23)))
    let home = try policy.ordinal(at: late)
    #expect(NamedStep(title: "Ask where something is", picked: true, day: home).index(in: [late], timezoneID: zone) == 0)
}
