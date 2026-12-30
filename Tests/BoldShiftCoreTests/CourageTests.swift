import Foundation
import Testing
@testable import BoldShiftCore

private func step(_ day: Int) throws -> Challenge {
    let json = #"{"id":\#(100 + day),"day":\#(day),"title":"T","description":"D","difficulty":"easy","baseXP":50,"category":"c","proTip":"","path":"introvert","gentle":"G","alternative":"A"}"#
    return try JSONDecoder().decode(Challenge.self, from: Data(json.utf8))
}
private func profile(steps: Int = 0, from start: Int = 100, note: String? = nil) throws -> Profile {
    var value = try Profile(timezoneID: "UTC", selectedPath: .social, preference: .standard)
    try value.mutate(.social) { progress in
        for day in stride(from: 1, through: steps, by: 1) {
            try progress.begin(step(day), variant: .standard, today: start + day - 1, entitled: true)
            try progress.complete(step(day), today: start + day - 1, entitled: true)
            if let note { try progress.reflect(challengeID: 100 + day, note: "\(note) \(day).") }
        }
    }
    return value
}

@Test func guessIsKeptFromStartToFinishAndCannotBeRewritten() throws {
    var value = try profile()
    try value.mutate(.social) {
        try $0.begin(step(1), variant: .standard, today: 100, entitled: false, expected: .quite)
        try $0.complete(step(1), today: 100, entitled: false)
        try $0.recordNerves(challengeID: 101, felt: .little)
    }
    #expect(value.progress(for: .social).nerveChecks == [NerveCheck(step: 1, guess: .quite, felt: .little)])
    #expect(value.progress(for: .social).nerveChecks.first?.outcome == .better)
    let saved = try JSONDecoder().decode(Profile.self, from: JSONEncoder().encode(value))
    #expect(saved == value)
    #expect(throws: (any Error).self) { try value.mutate(.social) { try $0.recordNerves(challengeID: 999, felt: .calm) } }
}

@Test func onlyStepsWithBothAnswersAreCompared() throws {
    var value = try profile(steps: 2)
    try value.mutate(.social) { try $0.recordNerves(challengeID: 101, felt: .calm) }
    #expect(value.progress(for: .social).nerveChecks.isEmpty)
}

@Test func veryNervousSuggestsGentleUnlessTheRatingSaysOtherwise() throws {
    var value = try profile(steps: 1)
    try value.mutate(.social) { try $0.recordNerves(challengeID: 101, felt: .very) }
    #expect(value.progress(for: .social).suggestion(today: 101, preference: .standard) == VersionSuggestion(variant: .gentle, reason: .feltNervous))
    try value.mutate(.social) { try $0.rate(challengeID: 101, rating: .right) }
    #expect(value.progress(for: .social).suggestion(today: 101, preference: .standard).variant == .standard)
}

@Test func filesFromBeforeTheseFeaturesStillOpen() throws {
    let value = try profile(steps: 2)
    let text = String(decoding: try JSONEncoder().encode(value), as: UTF8.self)
    for key in ["expected", "felt", "braveMomentRecords", "campFlagRecords"] { #expect(!text.contains(key)) }
    let old = try JSONDecoder().decode(Profile.self, from: Data(text.utf8))
    try old.validate()
    #expect(old.braveMoments.isEmpty && old.campFlags.isEmpty)
}

@Test func braveMomentsAddSparksWithoutMovingTheClimb() throws {
    var value = try profile(steps: 2)
    let id = UUID()
    try value.addBraveMoment(path: .social, kind: nil, text: "  Spoke up  ", today: 101, id: id)
    try value.addBraveMoment(path: .speaking, kind: .saidNo, text: "", today: 101)
    #expect(value.sparks(for: .social) == 3)
    #expect(value.progress(for: .social).completedCount == 2)
    #expect(value.braveMoments.first?.text == "Spoke up")
    #expect(throws: (any Error).self) { try value.addBraveMoment(path: .social, kind: nil, text: " \n", today: 101) }
    #expect(throws: (any Error).self) { try value.addBraveMoment(path: .social, kind: nil, text: String(repeating: "a", count: 1_025), today: 101) }
    try value.validate()
    try value.removeBraveMoment(id: id)
    #expect(value.sparks(for: .social) == 2)
}

@Test func daysInARowCountsStepsAndMomentsAndEndsQuietly() throws {
    var value = try profile(steps: 2)  // Days 100 and 101.
    #expect(value.daysInARow(today: 101) == 2)
    #expect(value.daysInARow(today: 102) == 2)  // Today isn't over yet.
    #expect(value.daysInARow(today: 103) == 0)
    try value.addBraveMoment(path: .speaking, kind: .spokeUp, text: "", today: 102)
    #expect(value.daysInARow(today: 103) == 3)
    try value.addBraveMoment(path: .social, kind: .spokeUp, text: "", today: 102)
    #expect(value.daysInARow(today: 102) == 3)
    #expect(value.daysInARow(today: 99) == 0)  // Clock set back.
}

@Test func flagsNeedAReachedCampAndShortWords() throws {
    var value = try profile(steps: 7, note: "Nobody looked up")
    #expect(value.campNotes(path: .social, camp: 1).count == 7)
    try value.plantFlag(path: .social, camp: 1, words: "First words")
    try value.plantFlag(path: .social, camp: 1, words: "Better words")
    #expect(value.campFlags.count == 1)
    #expect(value.campFlag(path: .social, camp: 1)?.words == "Better words")
    #expect(throws: (any Error).self) { try value.plantFlag(path: .social, camp: 2, words: "Not yet") }
    #expect(throws: (any Error).self) { try value.plantFlag(path: .social, camp: 1, words: String(repeating: "a", count: 41)) }
    try value.validate()
}

@Test func flagWordsComeFromTheirOwnNotes() {
    let lines = CampFlag.suggestions(from: ["Old note.", "Sat in the café for ten long minutes with my coat on. Nobody even looked up."])
    #expect(lines == ["Nobody even looked up.", "Old note."])
    #expect(CampFlag.suggestions(from: [String(repeating: "word ", count: 30)]).isEmpty)
}

@Test func versionTwoMigratesWithoutLosingCourageData() async throws {
    struct V2: Encodable { let version = 2; let profile: Profile }
    let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    defer { try? FileManager.default.removeItem(at: directory) }
    try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
    let url = directory.appendingPathComponent("progress.json")
    var original = try profile(steps: 7)
    try original.plantFlag(path: .social, camp: 1, words: "Kept going")
    try original.addBraveMoment(path: .speaking, kind: .spokeUp, text: "", today: 106)
    try original.mutate(.social) { try $0.recordNerves(challengeID: 101, felt: .little) }
    let legacy = try JSONEncoder().encode(V2(profile: original))
    try legacy.write(to: url)
    let migrated = try ProgressStore(url: url)
    #expect(await migrated.snapshot() == original)
    let manifest = try #require(JSONSerialization.jsonObject(with: Data(contentsOf: url)) as? [String: Any])
    #expect(manifest["version"] as? Int == 6)
    #expect(try ProgressStore.validateBackup(legacy) == original)
    let portable = try await migrated.exportBackup()
    #expect(try ProgressStore.validateBackup(portable) == original)
    try await migrated.transaction { try $0.removeFlag(path: .social, camp: 1) }
    let after = await migrated.snapshot()
    #expect(after.campFlags.isEmpty)
    #expect(after.braveMoments == original.braveMoments)
    #expect(after.progress(for: .social) == original.progress(for: .social))
}

@Test func repeatedStartCannotReplaceGuessAndActivityIdentity() throws {
    var progress = PathProgress()
    let challenge = try step(1)
    try progress.begin(challenge, variant: .standard, today: 100, entitled: false, expected: .quite)
    let first = try #require(progress.attempt)
    try progress.begin(challenge, variant: .standard, today: 100, entitled: false, expected: .calm)
    #expect(progress.attempt == first)
    #expect(throws: JourneyError.unavailable) {
        try progress.begin(challenge, variant: .gentle, today: 100, entitled: false)
    }
    progress.deferAttempt()
    try progress.begin(challenge, variant: .gentle, today: 100, entitled: false, expected: .little)
    let second = try #require(progress.attempt)
    #expect(second.activityKey(path: .social) != first.activityKey(path: .social))
    #expect(second.expected == .little)
}

@Test func plansPageSaysOnlyWhatIsTrue() throws {
    // The free camp comes first, so Pro always opens camp 2 or later, and nothing past the last camp.
    #expect(PlansFacts(progress: try profile().progress(for: .social)).nextCamp == 2)
    #expect(PlansFacts(progress: try profile(steps: 7).progress(for: .social)).nextCamp == 2)
    #expect(PlansFacts(progress: try profile(steps: 23).progress(for: .social)).nextCamp == 4)
    #expect(PlansFacts(progress: try profile(steps: 57).progress(for: .social)).nextCamp == nil)

    // Emotional answers belong to the learning recap, not the plans page.
    var earned = try profile(steps: 7)
    let withoutCheck = PlansFacts(progress: earned.progress(for: .social))
    try earned.mutate(.social) { try $0.recordNerves(challengeID: 101, felt: .very) }
    #expect(PlansFacts(progress: earned.progress(for: .social)) == withoutCheck)
}

@Test func guessAfterStartingIsGivenOnce() throws {
    var value = try profile()
    #expect(throws: (any Error).self) { try value.mutate(.social) { try $0.recordGuess(challengeID: 101, .quite) } }
    try value.mutate(.social) {
        try $0.begin(step(1), variant: .standard, today: 100, entitled: false)
        try $0.recordGuess(challengeID: 101, .quite)
    }
    #expect(value.progress(for: .social).attempt?.expected == .quite)
    #expect(throws: (any Error).self) { try value.mutate(.social) { try $0.recordGuess(challengeID: 101, .calm) } }
    #expect(throws: (any Error).self) { try value.mutate(.social) { try $0.recordGuess(challengeID: 102, .calm) } }
    try value.mutate(.social) {
        try $0.complete(step(1), today: 100, entitled: false)
        try $0.recordNerves(challengeID: 101, felt: .calm)
    }
    #expect(value.progress(for: .social).easierCount == 1)
}

@Test func encouragementSaysOnlyWhatTheirAnswersSay() throws {
    func line(_ felt: [Nerves?]) throws -> Encouragement? {
        var value = try profile()
        try value.mutate(.social) { progress in
            for (index, answer) in felt.enumerated() {
                try progress.begin(step(index + 1), variant: .standard, today: 100 + index, entitled: true, expected: .quite)
                try progress.complete(step(index + 1), today: 100 + index, entitled: true)
                if let answer { try progress.recordNerves(challengeID: 101 + index, felt: answer) }
            }
        }
        return value.progress(for: .social).encouragement
    }
    #expect(try line([]) == nil)
    #expect(try line([nil]) == nil)
    #expect(try line([.quite]) == nil)
    #expect(try line([.calm]) == .lastEasier)
    #expect(try line([.calm, .little]) == .lastTwoEasier)
    #expect(try line([.very]) == .hardAndDone)
    #expect(try line([.calm, .calm, .little, .very]) == .easier(3))
}

@Test func goalReadsNaturallyAfterFor() {
    #expect(Person(goal: "Speaking up in meetings").goalNeedsFor)
    #expect(!Person(goal: "To say what I think").goalNeedsFor)
    #expect(!Person(goal: "I\u{2019}m tired of hiding").goalNeedsFor)
    #expect(!Person().goalNeedsFor)
}

@Test func lookBackWaitsForACampAndShowsNervesOnlyWhenCalmer() throws {
    #expect(try profile(steps: 6).progress(for: .social).lookBack == nil)
    var value = try profile(steps: 7)
    let plain = try #require(value.progress(for: .social).lookBack)
    #expect(plain.first.challengeID == 101 && plain.latest.challengeID == 107)
    #expect(plain.calmer == nil)
    try value.mutate(.social) {
        try $0.recordNerves(challengeID: 101, felt: .little)
        try $0.recordNerves(challengeID: 107, felt: .quite)
    }
    #expect(value.progress(for: .social).lookBack?.calmer == nil)
    try value.mutate(.social) { try $0.recordNerves(challengeID: 107, felt: .calm) }
    let calmer = try #require(value.progress(for: .social).lookBack?.calmer)
    #expect(calmer.first == .little && calmer.latest == .calm)
}

@Test func welcomeOfferShowsThreeTimesOnDifferentDaysAndNeverAfterAHardOne() throws {
    let calm = try profile(steps: 2)   // days 100 and 101
    #expect(WelcomeOffer(shown: 0, lastDay: nil).canShow(to: calm, today: 101))
    #expect(!WelcomeOffer(shown: 1, lastDay: 101).canShow(to: calm, today: 101))
    #expect(!WelcomeOffer(shown: 1, lastDay: 103).canShow(to: calm, today: 102), "The clock went back")
    #expect(WelcomeOffer(shown: 1, lastDay: 101).canShow(to: calm, today: 102))
    #expect(!WelcomeOffer(shown: 1, lastDay: 101).isLast)
    #expect(WelcomeOffer(shown: 2, lastDay: 102).isLast)
    #expect(!WelcomeOffer(shown: 3, lastDay: 102).canShow(to: calm, today: 200))
    var hard = try profile(steps: 1)
    try hard.mutate(.social) { try $0.recordNerves(challengeID: 101, felt: .very) }
    #expect(!WelcomeOffer(shown: 0, lastDay: nil).canShow(to: hard, today: 100))
    #expect(WelcomeOffer(shown: 0, lastDay: nil).canShow(to: hard, today: 101))
    var harder = try profile()
    try harder.mutate(.social) {
        try $0.begin(step(1), variant: .standard, today: 100, entitled: false, expected: .calm)
        try $0.complete(step(1), today: 100, entitled: false)
        try $0.recordNerves(challengeID: 101, felt: .little)
    }
    #expect(!WelcomeOffer(shown: 0, lastDay: nil).canShow(to: harder, today: 100))
}

@Test func welcomePriceFollowsThePlansOnceTheFreeCampIsEarned() throws {
    let offer = WelcomeOffer(shown: 0, lastDay: nil)
    let early = try profile(steps: 6)
    let atCamp = try profile(steps: 7)
    let summit = try profile(steps: 60)
    #expect(!offer.canFollowPlans(to: early, today: 110))
    #expect(offer.canFollowPlans(to: atCamp, today: 110))
    #expect(!offer.canFollowPlans(to: summit, today: 200))
    var otherPath = atCamp
    otherPath.selectedPath = .speaking
    #expect(offer.canFollowPlans(to: otherPath, today: 110), "The camp was earned on another path")
    var hardDay = atCamp
    try hardDay.mutate(.social) { try $0.rate(challengeID: 107, rating: .hard) }
    #expect(!offer.canFollowPlans(to: hardDay, today: 106))
    #expect(offer.canFollowPlans(to: hardDay, today: 107))
    #expect(!WelcomeOffer(shown: 1, lastDay: 110).canFollowPlans(to: atCamp, today: 110))
    #expect(!WelcomeOffer(shown: 3, lastDay: 110).canFollowPlans(to: atCamp, today: 111))
}

@Test func lifetimeIsComparedWithMonthlyOnlyWhenItIsFair() throws {
    func months(_ lifetime: String?, _ monthly: String?, _ currency: String? = "USD", _ other: String? = "USD") -> Int? {
        PlansComparison.monthsAbove(lifetime: lifetime.flatMap { Decimal(string: $0) }, currency: currency,
                                    monthly: monthly.flatMap { Decimal(string: $0) }, monthlyCurrency: other)
    }
    #expect(months("79.99", "14.99") == 6)
    #expect(months("30", "10") == 4, "Exactly three months is not less than three")
    #expect(months("119.99", "10") == 12)
    #expect(months("120", "10") == nil)
    #expect(months("9.99", "14.99") == nil)
    #expect(months("79.99", "0") == nil)
    #expect(months(nil, "14.99") == nil)
    #expect(months("79.99", nil) == nil)
    #expect(months("79.99", "14.99", "USD", "EUR") == nil)
    #expect(months("79.99", "14.99", nil, nil) == nil)
}

/// Three begun paths can only come from Pro, so the fixture is built with it.
private func begun(_ paths: [BoldShiftCore.Path], selected: BoldShiftCore.Path) throws -> Profile {
    let root = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
    let curriculum = try Curriculum.load(Data(contentsOf: root.appendingPathComponent("Content/content.json")))
    var value = try Profile(timezoneID: "UTC", selectedPath: selected, preference: .standard)
    for path in paths {
        let first = try #require(curriculum.challenge(path: path, day: 1))
        try value.mutate(path) {
            try $0.begin(first, variant: .standard, today: 100, entitled: true)
            try $0.complete(first, today: 100, entitled: true)
        }
    }
    return value
}

@Test func twoPathsAreFreeAndTheThirdComesWithPro() throws {
    // Nothing finished: correcting the choice is free, as often as they like.
    var value = try begun([], selected: .social)
    for path in [BoldShiftCore.Path.speaking, .assertiveness, .social] {
        #expect(value.access(to: path, entitled: false) == .open)
        try value.switchPath(to: path, entitled: false)
    }
    // One begun: the next is their second. Looking at it uses nothing up.
    value = try begun([.social], selected: .social)
    #expect(value.access(to: .speaking, entitled: false) == .second)
    try value.switchPath(to: .speaking, entitled: false)
    #expect(value.access(to: .assertiveness, entitled: false) == .second)
    #expect(value.access(to: .social, entitled: false) == .open)
    // Two begun: back and forth is free, the third is refused and changes nothing.
    value = try begun([.social, .speaking], selected: .speaking)
    #expect(value.freePaths.map(Set.init) == [.social, .speaking])
    try value.switchPath(to: .social, entitled: false)
    let before = value
    #expect(value.access(to: .assertiveness, entitled: false) == .locked)
    #expect(throws: JourneyError.locked) { try value.switchPath(to: .assertiveness, entitled: false) }
    #expect(value == before)
    try value.switchPath(to: .assertiveness, entitled: true)
    #expect(value.selectedPath == .assertiveness)
}

@Test func afterProEndsTheyChooseTheTwoPathsToKeep() throws {
    var value = try begun([.social, .speaking, .assertiveness], selected: .social)
    #expect(value.freePaths == nil)
    #expect(value.access(to: .social, entitled: false) == .open)
    #expect(value.access(to: .speaking, entitled: false) == .keep)
    try value.switchPath(to: .speaking, entitled: false)
    #expect(value.access(to: .social, entitled: false) == .open)
    #expect(value.access(to: .assertiveness, entitled: false) == .locked)
    #expect(value.progress(for: .assertiveness).completedCount == 1, "Nothing is lost")
    let saved = try JSONDecoder().decode(Profile.self, from: JSONEncoder().encode(value))
    #expect(saved == value)
    // Pro again: everything opens, and a later end asks afresh.
    try value.switchPath(to: .assertiveness, entitled: true)
    #expect(value.access(to: .social, entitled: false) == .keep)
}

@Test func regularPriceIsOnlyCrossedOutWhenTheLaunchPriceIsLower() {
    func reduced(_ regular: String, _ launch: String, _ other: String = "USD") -> Bool {
        PlansComparison.isReduced(from: Decimal(string: regular)!, currency: "USD", to: Decimal(string: launch)!, launchCurrency: other)
    }
    #expect(reduced("79.99", "59.99"))
    #expect(!reduced("59.99", "59.99"))
    #expect(!reduced("49.99", "59.99"))
    #expect(!reduced("79.99", "0"))
    #expect(!reduced("79.99", "59.99", "EUR"))
}
