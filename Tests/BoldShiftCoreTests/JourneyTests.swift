import Foundation
import CoreGraphics
import ImageIO
import UniformTypeIdentifiers
import Testing
@testable import BoldShiftCore

private func challenge(_ day: Int, path: Path = .social, variants: Bool = true) throws -> Challenge {
    let object: [String: Any] = [
        "id": day + (path == .social ? 0 : path == .speaking ? 100 : 200),
        "day": day, "title": "Practice", "description": "A small step", "difficulty": "easy",
        "baseXP": 50, "category": "foundation", "proTip": "Practice",
        "path": path.rawValue, "gentle": variants ? "Smaller step" : "",
        "alternative": variants ? "Private practice" : ""
    ]
    return try JSONDecoder().decode(Challenge.self, from: JSONSerialization.data(withJSONObject: object))
}
/// Real generated JPEGs, not marker-only framing bytes or personal photo fixtures.
private func jpegFixture(width: Int = 8, height: Int = 8, brightness: CGFloat = 0.4) throws -> Data {
    let context = try #require(CGContext(data: nil, width: width, height: height, bitsPerComponent: 8,
        bytesPerRow: 0, space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue))
    context.setFillColor(red: brightness, green: 0.25, blue: 0.6, alpha: 1)
    context.fill(CGRect(x: 0, y: 0, width: CGFloat(width), height: CGFloat(height)))
    let image = try #require(context.makeImage())
    let data = NSMutableData()
    let destination = try #require(CGImageDestinationCreateWithData(data as CFMutableData, UTType.jpeg.identifier as CFString, 1, nil))
    CGImageDestinationAddImage(destination, image, nil)
    #expect(CGImageDestinationFinalize(destination))
    return data as Data
}

private func date(_ s: String) throws -> Date {
    try #require(ISO8601DateFormatter().date(from: s))
}

@Test func localMidnightAndDST() throws {
    let policy = try DayPolicy(timezoneID: "Asia/Aqtobe")
    let a = try policy.ordinal(at: date("2026-12-13T18:59:00Z"))
    let b = try policy.ordinal(at: date("2026-12-13T19:00:00Z"))
    #expect(b == a + 1)
    let ny = try DayPolicy(timezoneID: "America/New_York")
    let c = try ny.ordinal(at: date("2026-03-08T05:00:00Z"))
    let d = try ny.ordinal(at: date("2026-03-09T04:00:00Z"))
    #expect(d == c + 1)
}
@Test func civilDayRoundTripAcrossDSTAndTimezones() throws {
    for zone in ["Asia/Aqtobe", "America/New_York", "Pacific/Kiritimati", "Pacific/Honolulu"] {
        let policy = try DayPolicy(timezoneID: zone)
        for instant in ["2026-03-08T04:30:00Z", "2026-03-08T07:30:00Z",
                        "2026-11-01T05:30:00Z", "2026-12-31T23:59:00Z"] {
            let ordinal = try policy.ordinal(at: date(instant))
            let noon = try policy.date(for: ordinal)
            #expect(try policy.ordinal(at: noon) == ordinal)
            var calendar = Calendar(identifier: .gregorian)
            calendar.timeZone = try #require(TimeZone(identifier: zone))
            #expect(calendar.component(.hour, from: noon) == 12)
        }
    }
    // Samoa skipped 30 December 2011; never silently label it as the next day.
    let utc = try DayPolicy(timezoneID: "GMT")
    let skipped = try utc.ordinal(at: date("2011-12-30T12:00:00Z"))
    let apia = try DayPolicy(timezoneID: "Pacific/Apia")
    #expect(throws: JourneyError.invalidDate) { try apia.date(for: skipped) }
}

@Test func recentStepCountUsesSevenInclusiveDaysAndSelectedPath() throws {
    var profile = try Profile(timezoneID: "Asia/Aqtobe", selectedPath: .social, preference: .standard)
    for (step, day) in [10, 13, 16, 17, 21].enumerated() {
        let item = try challenge(step + 1)
        try profile.mutate(.social) {
            try $0.begin(item, variant: .standard, today: day, entitled: false)
            try $0.complete(item, today: day, entitled: false)
        }
    }
    let social = profile.progress(for: .social)
    #expect(social.recentStepCount(endingAt: 16) == 3)
    #expect(social.recentStepCount(endingAt: 17) == 3)
    #expect(social.recentStepCount(endingAt: 21) == 3)
    #expect(social.recentStepCount(endingAt: 28) == 0)
    #expect(social.recentStepCount(endingAt: 9) == 0)
    #expect(profile.progress(for: .speaking).recentStepCount(endingAt: 21) == 0)
    #expect(social.completedCount == 5)
    #expect(social.recentStepCount(endingAt: Int.max) == 0)
}

@Test func weeklyRecapCountsOnlyEarnedVariantsAndExplicitRatingsInWindow() throws {
    var profile = try Profile(timezoneID: "Asia/Aqtobe", selectedPath: .social, preference: .standard)
    let samples: [(Int, Variant, DifficultyRating?)] = [
        (9, .standard, .hard), (10, .gentle, .right), (11, .alternative, nil),
        (14, .standard, .hard), (15, .gentle, .right), (16, .standard, .easy),
        (17, .alternative, .hard)
    ]
    for (index, sample) in samples.enumerated() {
        let item = try challenge(index + 1)
        try profile.mutate(.social) {
            try $0.begin(item, variant: sample.1, today: sample.0, entitled: false)
            try $0.complete(item, today: sample.0, entitled: false)
            if let rating = sample.2 { try $0.rate(challengeID: item.id, rating: rating) }
        }
    }
    let before = profile
    let recap = profile.progress(for: .social).weeklyRecap(endingAt: 16)
    #expect(recap.completedCount == 5)
    #expect(recap.standardCount == 2)
    #expect(recap.gentleCount == 2)
    #expect(recap.privateCount == 1)
    #expect(recap.ratedCount == 4)
    #expect(recap.easyCount == 1)
    #expect(recap.rightCount == 2)
    #expect(recap.hardCount == 1)
    #expect(profile == before)
    let empty = profile.progress(for: .speaking).weeklyRecap(endingAt: 16)
    #expect(empty.completedCount == 0 && empty.ratedCount == 0)
    #expect(profile.progress(for: .social).weeklyRecap(endingAt: Int.min) == empty)
    #expect(profile.progress(for: .social).weeklyRecap(endingAt: Int.max) == empty)
    #expect(profile.progress(for: .social).weeklyRecap(endingAt: 24) == empty)

    // A later explicit edit updates the derived recap, but never changes awards.
    try profile.mutate(.social) { try $0.rate(challengeID: 3, rating: .right) }
    let edited = profile.progress(for: .social).weeklyRecap(endingAt: 16)
    #expect(edited.completedCount == 5)
    #expect(edited.ratedCount == 5 && edited.rightCount == 3)
    #expect(profile.progress(for: .social).xp == before.progress(for: .social).xp)
    let nextDay = profile.progress(for: .social).weeklyRecap(endingAt: 17)
    #expect(nextDay.completedCount == 5 && nextDay.privateCount == 2)
    #expect(nextDay.gentleCount == 1 && nextDay.hardCount == 2)
}

@Test func duplicateCompletionAndBackdating() throws {
    var p = PathProgress()
    let first = try challenge(1)
    try p.begin(first, variant: .gentle, today: 10, entitled: false)
    let completed = try p.complete(first, today: 10, entitled: false)
    let duplicate = try p.complete(first, today: 10, entitled: false)
    #expect(completed)
    #expect(!duplicate)
    #expect(p.xp == 25)
    let second = try challenge(2)
    #expect(throws: JourneyError.alreadyCompletedToday) {
        try p.begin(second, variant: .standard, today: 10, entitled: false)
    }
    #expect(throws: JourneyError.alreadyCompletedToday) {
        try p.begin(second, variant: .standard, today: 9, entitled: false)
    }
}
@Test func sevenFreeStopsThenGate() throws {
    var p = PathProgress()
    for day in 1...7 {
        let c = try challenge(day)
        try p.begin(c, variant: .standard, today: day, entitled: false)
        try p.complete(c, today: day, entitled: false)
    }
    let eighth = try challenge(8)
    #expect(throws: JourneyError.locked) {
        try p.begin(eighth, variant: .standard, today: 8, entitled: false)
    }
    try p.begin(eighth, variant: .standard, today: 8, entitled: true)
    #expect(throws: JourneyError.locked) {
        try p.complete(eighth, today: 8, entitled: false)
    }
    #expect(p.completedCount == 7)
    try p.complete(eighth, today: 8, entitled: true)
    #expect(p.completedCount == 8)
}
@Test func streakAndComeback() throws {
    var p = PathProgress()
    for day in 1...3 {
        let c = try challenge(day)
        try p.begin(c, variant: .standard, today: day, entitled: false)
        try p.complete(c, today: day, entitled: false)
    }
    #expect(p.currentStreak(today: 4) == 3)
    #expect(p.currentStreak(today: 5) == 0)
    #expect(p.longestStreak == 3)
    #expect(p.recommendation(today: 5, preference: .stretch) == .gentle)
    let next = try challenge(4)
    try p.begin(next, variant: .gentle, today: 5, entitled: false)
    try p.complete(next, today: 5, entitled: false)
    #expect(p.completedCount == 4)
    #expect(p.currentStreak(today: 5) == 1)
    #expect(p.longestStreak == 3)
}
@Test func noInventedVariantsAndDefer() throws {
    var p = PathProgress()
    let c = try challenge(1, variants: false)
    #expect(throws: JourneyError.missingVariant) {
        try p.begin(c, variant: .gentle, today: 1, entitled: false)
    }
    try p.begin(c, variant: .standard, today: 1, entitled: false)
    p.deferAttempt()
    #expect(throws: JourneyError.invalidCompletion) {
        try p.complete(c, today: 1, entitled: false)
    }
    #expect(p.completedCount == 0)
}
@Test func pathSwitchDoesNotReset() throws {
    var profile = try Profile(timezoneID: "Asia/Aqtobe", selectedPath: .social, preference: .standard)
    let c = try challenge(1)
    try profile.mutate(.social) {
        try $0.begin(c, variant: .standard, today: 1, entitled: false)
        try $0.complete(c, today: 1, entitled: false)
    }
    profile.selectedPath = .speaking
    #expect(profile.progress(for: .speaking).completedCount == 0)
    profile.selectedPath = .social
    #expect(profile.progress(for: .social).completedCount == 1)
}
@Test func ratingRecommendsGentle() throws {
    var p = PathProgress()
    let c = try challenge(1)
    try p.begin(c, variant: .standard, today: 1, entitled: false)
    try p.complete(c, today: 1, entitled: false)
    try p.rate(challengeID: c.id, rating: .hard)
    #expect(p.recommendation(today: 2, preference: .stretch) == .gentle)
}
@Test func persistenceAndCorruptFileNeverReset() async throws {
    let folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    defer { try? FileManager.default.removeItem(at: folder) }
    let url = folder.appendingPathComponent("progress.json")
    let initial = try Profile(timezoneID: "Asia/Aqtobe", selectedPath: .social, preference: .standard)
    let store = try ProgressStore(url: url, initial: initial)
    try await store.transaction { $0.selectedPath = .speaking }
    let reopened = try ProgressStore(url: url, initial: initial)
    let snapshot = await reopened.snapshot()
    #expect(snapshot.selectedPath == .speaking)
    // With both copies damaged, it stops and touches nothing.
    let corrupt = Data("not json".utf8)
    try corrupt.write(to: url)
    try corrupt.write(to: ProgressStore.secondCopyURL(for: url))
    #expect(throws: (any Error).self) { try ProgressStore(url: url, initial: initial) }
    #expect(try Data(contentsOf: url) == corrupt)
}
@Test func failedTransactionDoesNotPublish() async throws {
    let folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    defer { try? FileManager.default.removeItem(at: folder) }
    let url = folder.appendingPathComponent("progress.json")
    let initial = try Profile(timezoneID: "Asia/Aqtobe", selectedPath: .social, preference: .standard)
    let store = try ProgressStore(url: url, initial: initial)
    try FileManager.default.removeItem(at: url)
    try FileManager.default.createDirectory(at: url, withIntermediateDirectories: false)
    do {
        try await store.transaction { $0.selectedPath = .speaking }
        Issue.record("Expected write failure")
    } catch {}
    let snapshot = await store.snapshot()
    #expect(snapshot == initial)
}

@Test func crossPathChallengeCannotBeCompleted() throws {
    var p = PathProgress(path: .social)
    let wrong = try challenge(1, path: .speaking)
    #expect(throws: JourneyError.unavailable) {
        try p.begin(wrong, variant: .standard, today: 1, entitled: false)
    }
    let right = try challenge(1)
    try p.begin(right, variant: .standard, today: 1, entitled: false)
    #expect(throws: JourneyError.unavailable) {
        try p.complete(wrong, today: 1, entitled: false)
    }
    #expect(p.completedCount == 0)
    #expect(try p.complete(right, today: 1, entitled: false))
}

@Test func bundledCurriculumIsValidAndAllStepsHaveVariants() throws {
    let root = URL(fileURLWithPath: #filePath).deletingLastPathComponent()
        .deletingLastPathComponent().deletingLastPathComponent()
    let curriculum = try Curriculum.load(Data(contentsOf: root.appendingPathComponent("Content/content.json")))
    for path in Path.allCases {
        let items = curriculum.ordered(path)
        #expect(items.count == 60)
        for item in items {
            #expect(item.supports(.gentle))
            #expect(item.supports(.alternative))
        }
    }
}
@Test func openingMissingProfileDoesNotCreateIt() throws {
    let folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    defer { try? FileManager.default.removeItem(at: folder) }
    let url = folder.appendingPathComponent("progress.json")
    #expect(throws: (any Error).self) { try ProgressStore(url: url) }
    #expect(!FileManager.default.fileExists(atPath: url.path))
}
@Test func onboardingSituationSurvivesReopen() async throws {
    let folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    defer { try? FileManager.default.removeItem(at: folder) }
    let url = folder.appendingPathComponent("progress.json")
    let initial = try Profile(timezoneID: "Asia/Aqtobe", selectedPath: .speaking,
                              preference: .gentle, preferredSituation: .interview)
    _ = try ProgressStore(url: url, initial: initial)
    let reopened = try ProgressStore(url: url)
    let profile = await reopened.snapshot()
    #expect(profile.preferredSituation == .interview)
    #expect(profile.preference == .gentle)
}

@Test func onboardingStartsPreviewedExerciseInInitialWrite() async throws {
    let root = URL(fileURLWithPath: #filePath).deletingLastPathComponent()
        .deletingLastPathComponent().deletingLastPathComponent()
    let curriculum = try Curriculum.load(Data(contentsOf: root.appendingPathComponent("Content/content.json")))
    let now = try date("2026-12-28T19:01:00Z")
    let seed: UInt64 = 42
    let today = try DayPolicy(timezoneID: "Asia/Aqtobe").ordinal(at: now)
    for path in Path.allCases {
        for variant in [Variant.standard, .gentle, .alternative] {
            let preview = try #require(curriculum.offered(path: path, day: 1, seed: seed))
            let profile = try Profile.startingJourney(timezoneID: "Asia/Aqtobe", selectedPath: path,
                preference: .gentle, preferredSituation: .conversation, exerciseSeed: seed,
                preview: preview, variant: variant, curriculum: curriculum, now: now)
            let folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
            defer { try? FileManager.default.removeItem(at: folder) }
            let url = folder.appendingPathComponent("progress.json")
            _ = try ProgressStore(url: url, initial: profile, curriculum: curriculum)
            let reopened = try ProgressStore(url: url, curriculum: curriculum)
            let snapshot = await reopened.snapshot()
            #expect(snapshot == profile)
            let progress = snapshot.progress(for: path)
            let attempt = try #require(progress.attempt)
            #expect(attempt.challengeID == preview.id)
            #expect(attempt.variant == variant)
            #expect(attempt.dayOrdinal == today)
            #expect(progress.completedCount == 0)
            #expect(progress.xp == 0)
            #expect(Path.allCases.filter { $0 != path }.allSatisfy { snapshot.progress(for: $0).attempt == nil })
        }
    }
}

@Test func onboardingStartLaterAndMismatchedPreview() async throws {
    let root = URL(fileURLWithPath: #filePath).deletingLastPathComponent()
        .deletingLastPathComponent().deletingLastPathComponent()
    let curriculum = try Curriculum.load(Data(contentsOf: root.appendingPathComponent("Content/content.json")))
    let now = try date("2026-12-28T19:01:00Z")
    let seed: UInt64 = 42
    let preview = try #require(curriculum.offered(path: .social, day: 1, seed: seed))
    let profile = try Profile.startingJourney(timezoneID: "Asia/Aqtobe", selectedPath: .social,
        preference: .standard, preferredSituation: nil, exerciseSeed: seed, preview: preview,
        variant: nil, curriculum: curriculum, now: now)
    let folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    defer { try? FileManager.default.removeItem(at: folder) }
    let url = folder.appendingPathComponent("progress.json")
    _ = try ProgressStore(url: url, initial: profile, curriculum: curriculum)
    let opened = try ProgressStore(url: url, curriculum: curriculum)
    let snapshot = await opened.snapshot()
    #expect(snapshot.progress(for: .social).attempt == nil)
    #expect(snapshot.progress(for: .social).xp == 0)
    #expect(curriculum.resolved(profile: snapshot, path: .social, day: 1) == preview)
    let wrong = try #require(curriculum.candidates(path: .social, day: 1).first { $0.id != preview.id })
    #expect(throws: JourneyError.unavailable) {
        try Profile.startingJourney(timezoneID: "Asia/Aqtobe", selectedPath: .social,
            preference: .standard, preferredSituation: nil, exerciseSeed: seed, preview: wrong,
            variant: .standard, curriculum: curriculum, now: now)
    }
    let otherPath = try #require(curriculum.offered(path: .speaking, day: 1, seed: seed))
    #expect(throws: JourneyError.unavailable) {
        try Profile.startingJourney(timezoneID: "Asia/Aqtobe", selectedPath: .social,
            preference: .standard, preferredSituation: nil, exerciseSeed: seed, preview: otherPath,
            variant: nil, curriculum: curriculum, now: now)
    }
}

@Test func reflectionsPersistAndCanBeRemoved() async throws {
    let folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    defer { try? FileManager.default.removeItem(at: folder) }
    let url = folder.appendingPathComponent("progress.json")
    let initial = try Profile(timezoneID: "Asia/Aqtobe", selectedPath: .social, preference: .standard)
    let store = try ProgressStore(url: url, initial: initial)
    let c = try challenge(1)
    try await store.transaction { profile in
        try profile.mutate(.social) {
            try $0.begin(c, variant: .standard, today: 1, entitled: false)
            try $0.complete(c, today: 1, entitled: false)
            try $0.reflect(challengeID: c.id, note: " A small win ")
        }
    }
    let reopened = try ProgressStore(url: url)
    let before = await reopened.snapshot()
    #expect(before.progress(for: .social).completions.first?.reflection == "A small win")
    try await reopened.transaction { profile in
        try profile.mutate(.social) { try $0.reflect(challengeID: c.id, note: "  ") }
    }
    let after = await reopened.snapshot()
    #expect(after.progress(for: .social).completions.first?.reflection == nil)
    #expect(after.progress(for: .social).completedCount == 1)
    #expect(after.progress(for: .social).xp == 50)
}
@Test func invalidReflectionDoesNotMutateProgress() throws {
    var p = PathProgress()
    let c = try challenge(1)
    try p.begin(c, variant: .standard, today: 1, entitled: false)
    try p.complete(c, today: 1, entitled: false)
    let before = p
    #expect(throws: JourneyError.reflectionTooLong) {
        try p.reflect(challengeID: c.id, note: String(repeating: "a", count: 16_385))
    }
    #expect(throws: JourneyError.unavailable) {
        try p.reflect(challengeID: 9999, note: "Not a completion")
    }
    #expect(p == before)
}
@Test func backupRoundTripAndInvalidRestoreRollback() async throws {
    let folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    defer { try? FileManager.default.removeItem(at: folder) }
    let url = folder.appendingPathComponent("progress.json")
    let initial = try Profile(timezoneID: "Asia/Aqtobe", selectedPath: .social, preference: .standard)
    let store = try ProgressStore(url: url, initial: initial)
    let backup = try await store.exportBackup()
    #expect(try ProgressStore.validateBackup(backup) == initial)
    try await store.transaction { $0.selectedPath = .speaking }
    let current = await store.snapshot()
    let bytes = try Data(contentsOf: url)
    do {
        try await store.restoreBackup(Data("broken".utf8))
        Issue.record("Corrupt backup was accepted")
    } catch {}
    let unchanged = await store.snapshot()
    #expect(unchanged == current)
    #expect(try Data(contentsOf: url) == bytes)
    try await store.restoreBackup(backup)
    let restored = await store.snapshot()
    #expect(restored == initial)
    let reopened = try ProgressStore(url: url)
    let persisted = await reopened.snapshot()
    #expect(persisted == initial)
}
@Test func unsupportedBackupVersionRejected() throws {
    let folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    defer { try? FileManager.default.removeItem(at: folder) }
    let url = folder.appendingPathComponent("progress.json")
    let profile = try Profile(timezoneID: "Asia/Aqtobe", selectedPath: .social, preference: .standard)
    _ = try ProgressStore(url: url, initial: profile)
    let data = try Data(contentsOf: url)
    var object = try #require(JSONSerialization.jsonObject(with: data) as? [String: Any])
    object["version"] = 999
    let future = try JSONSerialization.data(withJSONObject: object)
    #expect(throws: JourneyError.unsupportedVersion) { try ProgressStore.validateBackup(future) }
}

@Test func calendarUsesActualCompletionsAndPreservesGaps() throws {
    var p = PathProgress()
    for (step, ordinal) in [(1, 100), (2, 103), (3, 104)] {
        let c = try challenge(step)
        try p.begin(c, variant: .standard, today: ordinal, entitled: false)
        try p.complete(c, today: ordinal, entitled: false)
    }
    let days = p.recentActivity(endingAt: 105)
    #expect(days.map(\.ordinal) == Array(78...105))
    #expect(days.filter(\.completed).map(\.ordinal) == [100, 103, 104])
    #expect(days.last?.completed == false)
    #expect(p.recentActivity(endingAt: 140).allSatisfy { !$0.completed })
    #expect(p.recentActivity(endingAt: Int.min).isEmpty)
    #expect(p.recentActivity(endingAt: Int.max).isEmpty)
}
@Test func calendarIsPathSpecific() throws {
    var profile = try Profile(timezoneID: "Asia/Aqtobe", selectedPath: .social, preference: .standard)
    let c = try challenge(1)
    try profile.mutate(.social) {
        try $0.begin(c, variant: .standard, today: 100, entitled: false)
        try $0.complete(c, today: 100, entitled: false)
    }
    profile.selectedPath = .speaking
    #expect(profile.progress(for: .speaking).recentActivity(endingAt: 100).allSatisfy { !$0.completed })
    #expect(profile.progress(for: .social).recentActivity(endingAt: 100).last?.completed == true)
}

@Test func campBoundariesAreDerivedFromCompletedSteps() throws {
    var p = PathProgress()
    #expect(p.camps.map(\.lastStep) == [7,14,21,28,35,42,49,56,60])
    #expect(p.currentCamp == 1)
    #expect(p.camps.allSatisfy { !$0.reached })
    for step in 1...60 {
        let c = try challenge(step)
        try p.begin(c, variant: .standard, today: step * 2, entitled: true)
        try p.complete(c, today: step * 2, entitled: true)
        #expect(p.currentCamp == min(step / 7 + 1, 9))
        #expect(p.reachedHalfway == (step >= 30))
        #expect(p.reachedSummit == (step == 60))
        #expect(p.camps.reduce(0) { $0 + $1.completedSteps } == step)
        #expect(p.camps.filter(\.reached).count == (step == 60 ? 9 : step / 7))
    }
}

@Test func reflectionMoodIsOptionalAndIndependentOfDifficulty() throws {
    var p = PathProgress()
    let c = try challenge(1)
    try p.begin(c, variant: .standard, today: 1, entitled: false)
    try p.complete(c, today: 1, entitled: false)
    try p.rate(challengeID: c.id, rating: .hard)
    try p.reflect(challengeID: c.id, note: "", mood: .positive)
    #expect(p.completions.first?.mood == .positive)
    #expect(p.completions.first?.reflection == nil)
    #expect(p.completions.first?.rating == .hard)
    #expect(p.recommendation(today: 2, preference: .standard) == .gentle)
    let data = try JSONEncoder().encode(p)
    let reopened = try JSONDecoder().decode(PathProgress.self, from: data)
    #expect(reopened == p)
    try p.reflect(challengeID: c.id, note: "", mood: nil)
    #expect(p.completions.first?.mood == nil)
    #expect(p.completedCount == 1)
}

@Test func curriculumBoundStoreRejectsUnknownChallengeIdentity() async throws {
    let root = URL(fileURLWithPath: #filePath).deletingLastPathComponent()
        .deletingLastPathComponent().deletingLastPathComponent()
    let catalog = try Curriculum.load(Data(contentsOf: root.appendingPathComponent("Content/content.json")))
    let first = try #require(catalog.ordered(.social).first)
    let folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    defer { try? FileManager.default.removeItem(at: folder) }
    let url = folder.appendingPathComponent("progress.json")
    let initial = try Profile(timezoneID: "Asia/Aqtobe", selectedPath: .social, preference: .standard)
    let store = try ProgressStore(url: url, initial: initial, curriculum: catalog)
    var object = try #require(JSONSerialization.jsonObject(with: JSONEncoder().encode(first)) as? [String: Any])
    object["id"] = Int.max
    let bogus = try JSONDecoder().decode(Challenge.self, from: JSONSerialization.data(withJSONObject: object))
    do {
        try await store.transaction { p in
            try p.mutate(.social) { try $0.begin(bogus, variant: .standard, today: 1, entitled: false) }
        }
        Issue.record("Accepted an unknown challenge ID")
    } catch let error as JourneyError {
        #expect(error == .invalidState)
    }
    #expect(await store.snapshot() == initial)
    try await store.transaction { p in
        try p.mutate(.social) {
            try $0.begin(first, variant: .standard, today: 1, entitled: false)
            try $0.complete(first, today: 1, entitled: false)
        }
    }
    let backup = try await store.exportBackup()
    #expect(try ProgressStore.validateBackup(backup, curriculum: catalog).progress(for: .social).completedCount == 1)
}
@Test func oldCompletionWithoutMoodDecodes() throws {
    let data = Data("""
    {"challengeID":1,"dayOrdinal":1,"variant":"standard","xp":50,"reflection":"Old note","rating":"right"}
    """.utf8)
    let completion = try JSONDecoder().decode(Completion.self, from: data)
    #expect(completion.mood == nil)
    #expect(completion.reflection == "Old note")
    #expect(completion.rating == .right)
}

@Test func trailWindowContainsNextStepAndNeverExceedsCurriculum() throws {
    var progress = PathProgress()
    for step in 0...60 {
        #expect(progress.trailSteps.count == 7)
        #expect(progress.trailSteps.allSatisfy { (1...60).contains($0) })
        #expect(progress.trailSteps.contains(min(step + 1, 60)))
        if step < 60 {
            let next = try challenge(step + 1)
            try progress.begin(next, variant: .standard, today: step + 1, entitled: true)
            try progress.complete(next, today: step + 1, entitled: true)
        }
    }
}

@Test func privacySessionLocksAndRejectsStaleAuthentication() throws {
    var session = PrivacySession(enabled: true)
    #expect(!session.allowsContent)
    let tokenCandidate = session.begin(.unlock)
    let token = try #require(tokenCandidate)
    let result1 = session.begin(.unlock) == nil
    #expect(result1)
    session.background()
    let result2 = session.resolve(token: token, success: true)
    #expect(!result2)
    #expect(!session.allowsContent)
    let retryCandidate = session.begin(.unlock)
    let retry = try #require(retryCandidate)
    let result3 = session.resolve(token: retry, success: true)
    #expect(result3)
    #expect(session.allowsContent)
    let disableCandidate = session.begin(.disable)
    let disable = try #require(disableCandidate)
    session.background()
    let result4 = session.resolve(token: disable, success: true)
    #expect(!result4)
    #expect(session.enabled)
    #expect(!session.allowsContent)
}
@Test func privacyPreferenceChangesOnlyAfterSuccessfulAuthentication() throws {
    var session = PrivacySession(enabled: false)
    let tokenCandidate = session.begin(.enable)
    let token = try #require(tokenCandidate)
    let result5 = session.resolve(token: token, success: false)
    #expect(result5)
    #expect(!session.enabled)
    let retryCandidate = session.begin(.enable)
    let retry = try #require(retryCandidate)
    let result6 = session.resolve(token: retry, success: true)
    #expect(result6)
    #expect(session.enabled)
    #expect(session.allowsContent)
    let disableCandidate = session.begin(.disable)
    let disable = try #require(disableCandidate)
    let result7 = session.resolve(token: disable, success: true)
    #expect(result7)
    #expect(!session.enabled)
    #expect(session.allowsContent)
}

@Test func recoveryPreservesDamagedBytesAndRejectsHealthyPrimary() async throws {
    let root = URL(fileURLWithPath: #filePath).deletingLastPathComponent()
        .deletingLastPathComponent().deletingLastPathComponent()
    let catalog = try Curriculum.load(Data(contentsOf: root.appendingPathComponent("Content/content.json")))
    let folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    defer { try? FileManager.default.removeItem(at: folder) }
    let url = folder.appendingPathComponent("progress.json")
    let initial = try Profile(timezoneID: "Asia/Aqtobe", selectedPath: .social, preference: .standard)
    let store = try ProgressStore(url: url, initial: initial, curriculum: catalog)
    let backup = try await store.exportBackup()
    #expect(throws: JourneyError.invalidState) {
        try ProgressStore.recoverDamagedPrimary(at: url, from: backup, curriculum: catalog)
    }
    let broken = Data("unreadable progress".utf8)
    try broken.write(to: url, options: .atomic)
    #expect(throws: (any Error).self) {
        try ProgressStore.recoverDamagedPrimary(at: url, from: Data(), curriculum: catalog)
    }
    #expect(try Data(contentsOf: url) == broken)
    let retained = try ProgressStore.recoverDamagedPrimary(at: url, from: backup, curriculum: catalog)
    #expect(try Data(contentsOf: retained) == broken)
    let reopened = try ProgressStore(url: url, curriculum: catalog)
    #expect(await reopened.snapshot() == initial)
}

@Test func recoveryNeverDowngradesFutureSchema() async throws {
    let root = URL(fileURLWithPath: #filePath).deletingLastPathComponent()
        .deletingLastPathComponent().deletingLastPathComponent()
    let catalog = try Curriculum.load(Data(contentsOf: root.appendingPathComponent("Content/content.json")))
    let folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    defer { try? FileManager.default.removeItem(at: folder) }
    let url = folder.appendingPathComponent("progress.json")
    let initial = try Profile(timezoneID: "Asia/Aqtobe", selectedPath: .social, preference: .standard)
    let store = try ProgressStore(url: url, initial: initial, curriculum: catalog)
    let backup = try await store.exportBackup()
    let future = Data(#"{"version":999,"differentSchema":true}"#.utf8)
    try future.write(to: url, options: .atomic)
    #expect(throws: JourneyError.unsupportedVersion) {
        try ProgressStore.recoverDamagedPrimary(at: url, from: backup, curriculum: catalog)
    }
    #expect(try Data(contentsOf: url) == future)
    // Only the file itself and its second copy: nothing was moved aside.
    #expect(try FileManager.default.contentsOfDirectory(atPath: folder.path).count == 2)
}

@Test func personalPracticeDoesNotAffectJourneyAndIsIdempotent() throws {
    var p = try Profile(timezoneID: "Asia/Aqtobe", selectedPath: .social, preference: .standard)
    let id = UUID()
    let before = p.paths
    try p.addPersonalPractice(path: .social, title: " Ask a question ", today: 5, id: id)
    #expect(p.personalPractices.first?.title == "Ask a question")
    #expect(throws: JourneyError.invalidPractice) { try p.addPersonalPractice(path: .social, title: "duplicate", today: 5, id: id) }
    #expect(throws: JourneyError.invalidDate) { try p.completePersonalPractice(id: id, today: 4) }
    let first = try p.completePersonalPractice(id: id, today: 5)
    let duplicate = try p.completePersonalPractice(id: id, today: 6)
    #expect(first)
    #expect(!duplicate)
    #expect(p.personalPractices.first?.completedDay == 5)
    #expect(p.paths == before)
    try p.validate()
    let restored = try JSONDecoder().decode(Profile.self, from: JSONEncoder().encode(p))
    #expect(restored == p)
    try p.removePersonalPractice(id: id)
    #expect(p.personalPractices.isEmpty)
}
@Test func skillCheckInsAreOptionalPathSpecificAndWeekly() throws {
    var p = try Profile(timezoneID: "Asia/Aqtobe", selectedPath: .social, preference: .standard)
    let before = p.paths
    let id = UUID()
    try p.recordSkillCheckIn(path: .social, ease: .difficult, today: 10, id: id)
    try p.recordSkillCheckIn(path: .social, ease: .manageable, today: 10)
    #expect(p.skillCheckIns.count == 1)
    #expect(p.skillCheckIns.first?.id == id)
    #expect(p.skillCheckIns.first?.ease == .manageable)
    #expect(throws: JourneyError.checkInTooSoon) { try p.recordSkillCheckIn(path: .social, ease: .comfortable, today: 16) }
    try p.recordSkillCheckIn(path: .speaking, ease: .comfortable, today: 11)
    try p.recordSkillCheckIn(path: .social, ease: .comfortable, today: 17)
    #expect(p.skillCheckIns.count == 3)
    #expect(p.paths == before)
    try p.validate()
    try p.removeSkillCheckIn(id: id)
    #expect(p.skillCheckIns.count == 2)
}
@Test func legacyProfileWithoutPracticeAndCheckInsDecodes() throws {
    let initial = try Profile(timezoneID: "Asia/Aqtobe", selectedPath: .social, preference: .standard)
    let data = try JSONEncoder().encode(initial)
    let decoded = try JSONDecoder().decode(Profile.self, from: data)
    #expect(decoded.personalPractices.isEmpty)
    #expect(decoded.skillCheckIns.isEmpty)
    try decoded.validate()
}

@Test func recoveryCopyDeletionCannotRemoveActiveProgressOrUnrelatedFiles() async throws {
    let root = URL(fileURLWithPath: #filePath).deletingLastPathComponent()
        .deletingLastPathComponent().deletingLastPathComponent()
    let catalog = try Curriculum.load(Data(contentsOf: root.appendingPathComponent("Content/content.json")))
    let folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    defer { try? FileManager.default.removeItem(at: folder) }
    let url = folder.appendingPathComponent("progress.json")
    let initial = try Profile(timezoneID: "Asia/Aqtobe", selectedPath: .social, preference: .standard)
    let store = try ProgressStore(url: url, initial: initial, curriculum: catalog)
    let backup = try await store.exportBackup()
    try Data("broken".utf8).write(to: url, options: .atomic)
    let retained = try ProgressStore.recoverDamagedPrimary(at: url, from: backup, curriculum: catalog)
    let unrelated = folder.appendingPathComponent("unrelated.json")
    try Data("keep".utf8).write(to: unrelated)
    let reopened = try ProgressStore(url: url, curriculum: catalog)
    let files = try await reopened.retainedRecoveryFiles()
    let file = try #require(files.first)
    #expect(files.count == 1)
    #expect(file.byteCount == 6)
    try await reopened.removeRetainedRecoveryFile(id: file.id)
    #expect(!FileManager.default.fileExists(atPath: retained.path))
    #expect(FileManager.default.fileExists(atPath: unrelated.path))
    let persisted = try ProgressStore.validateBackup(Data(contentsOf: url), curriculum: catalog)
    #expect(persisted == initial)
    #expect(await reopened.snapshot() == initial)
}

@Test func proGrantFailsClosedForExpiredRevokedOrWrongShape() {
    let now = Date(timeIntervalSince1970: 1000)
    #expect(ProGrant(product: .monthly, expiration: now.addingTimeInterval(1)).allowsAccess(at: now))
    #expect(!ProGrant(product: .monthly, expiration: now).allowsAccess(at: now))
    #expect(!ProGrant(product: .monthly, expiration: nil).allowsAccess(at: now))
    #expect(!ProGrant(product: .lifetime, expiration: nil, revoked: true).allowsAccess(at: now))
    #expect(!ProGrant(product: .lifetime, expiration: nil, upgraded: true).allowsAccess(at: now))
    #expect(!ProGrant(product: .lifetime, expiration: now).allowsAccess(at: now))
    #expect(ProGrant(product: .lifetime, expiration: nil).allowsAccess(at: now))
    #expect(ProProduct(rawValue: "unknown") == nil)
}
@Test func transactionAcknowledgementRequiresVerifiedProductDelivery() {
    let now = Date(timeIntervalSince1970: 1000)
    let activeMonthly = ProGrant(product: .monthly, expiration: now.addingTimeInterval(3600))
    let lifetime = ProGrant(product: .lifetime, expiration: nil)
    let expired = ProGrant(product: .monthly, expiration: now)
    let grace = ProGrant(product: .monthly, expiration: now, gracePeriodExpiration: now.addingTimeInterval(60))
    let revoked = ProGrant(product: .lifetime, expiration: nil, revoked: true)
    let upgraded = ProGrant(product: .monthly, expiration: now, upgraded: true)
    let malformed = ProGrant(product: .monthly, expiration: nil)
    #expect(!activeMonthly.canFinish(after: [], at: now))
    #expect(!activeMonthly.canFinish(after: [lifetime], at: now))
    #expect(!lifetime.canFinish(after: [activeMonthly], at: now))
    #expect(activeMonthly.canFinish(after: [activeMonthly], at: now))
    #expect(lifetime.canFinish(after: [lifetime], at: now))
    #expect(!expired.canFinish(after: [expired], at: now))
    #expect(expired.canFinish(after: [grace], at: now))
    #expect(!expired.canFinish(after: [grace], at: now.addingTimeInterval(60)))
    #expect(revoked.canFinish(after: [], at: now))
    #expect(upgraded.canFinish(after: [], at: now))
    #expect(!malformed.canFinish(after: [activeMonthly], at: now))
}

@Test func proExpiryNeverResetsEarnedJourneyOrPermitsPaidCompletion() throws {
    var progress = PathProgress(path: .social)
    for step in 1...7 {
        let exercise = try challenge(step)
        try progress.begin(exercise, variant: .standard, today: step, entitled: false)
        try progress.complete(exercise, today: step, entitled: false)
    }
    let paid = try challenge(8)
    try progress.begin(paid, variant: .gentle, today: 8, entitled: true)
    let before = progress
    #expect(throws: JourneyError.locked) {
        try progress.complete(paid, today: 8, entitled: false)
    }
    #expect(progress == before)
    #expect(progress.completedCount == 7)
    #expect(progress.availability(today: 8, entitled: false) == .locked)
    #expect(try progress.complete(paid, today: 8, entitled: true))
    #expect(progress.completedCount == 8)
}

@Test func reminderTimeRejectsInvalidValues() {
    #expect(ReminderTime(hour: 0, minute: 0) != nil)
    #expect(ReminderTime(hour: 23, minute: 59) != nil)
    #expect(ReminderTime(hour: 24, minute: 0) == nil)
    #expect(ReminderTime(hour: 7, minute: 60) == nil)
    #expect(ReminderTime(hour: -1, minute: 15) == nil)
}

@Test func journeyPresentationDistinguishesClockRollbackAndComeback() throws {
    var p = PathProgress()
    #expect(p.pipState(today: 1) == .firstStep)
    #expect(p.availability(today: 1, entitled: false) == .ready)
    let first = try challenge(1)
    try p.begin(first, variant: .standard, today: 10, entitled: false)
    try p.complete(first, today: 10, entitled: false)
    let scale = p.pipScale
    #expect(p.availability(today: 9, entitled: false) == .clockBehind)
    #expect(p.availability(today: 10, entitled: false) == .completeToday)
    #expect(p.pipState(today: 10) == .completed)
    #expect(p.pipState(today: 11) == .ready)
    #expect(p.pipState(today: 12) == .returning)
    #expect(p.pipScale == scale)
    #expect(p.pipScale > 1)
}
@Test func variantPreviewNeverSubstitutesMissingAlternative() throws {
    let supported = try challenge(1)
    #expect(supported.text(for: .gentle) == "Smaller step")
    #expect(supported.text(for: .alternative) == "Private practice")
    let unsupported = try challenge(1, variants: false)
    #expect(unsupported.text(for: .gentle) == nil)
    #expect(unsupported.text(for: .standard) == unsupported.description)
}

@Test func profileMutationCannotSilentlyResetEarnedProgress() throws {
    var p = try Profile(timezoneID: "Asia/Aqtobe", selectedPath: .social, preference: .standard)
    let first = try challenge(1)
    try p.mutate(.social) {
        try $0.begin(first, variant: .standard, today: 1, entitled: false)
        try $0.complete(first, today: 1, entitled: false)
    }
    let original = p
    #expect(throws: JourneyError.invalidState) {
        try p.mutate(.social) { $0 = PathProgress(path: .social) }
    }
    #expect(p == original)
    #expect(throws: JourneyError.invalidState) {
        try p.mutate(.social) { $0 = PathProgress(path: .speaking) }
    }
    #expect(p == original)
}
@Test func boundedBackupReadRejectsOversizeWithoutDeletingSource() throws {
    let folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
    defer { try? FileManager.default.removeItem(at: folder) }
    let url = folder.appendingPathComponent("large.json")
    let bytes = Data(repeating: 0, count: ProgressStore.maximumBackupBytes + 1)
    try bytes.write(to: url)
    #expect(throws: JourneyError.invalidState) { try ProgressStore.readBackup(at: url) }
    #expect(try Data(contentsOf: url) == bytes)
}
@Test func freshInstallBackupCannotOverwriteExistingPrimary() async throws {
    let root = URL(fileURLWithPath: #filePath).deletingLastPathComponent()
        .deletingLastPathComponent().deletingLastPathComponent()
    let catalog = try Curriculum.load(Data(contentsOf: root.appendingPathComponent("Content/content.json")))
    let folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    defer { try? FileManager.default.removeItem(at: folder) }
    let source = folder.appendingPathComponent("source.json")
    let target = folder.appendingPathComponent("target.json")
    let initial = try Profile(timezoneID: "Asia/Aqtobe", selectedPath: .social, preference: .standard)
    let store = try ProgressStore(url: source, initial: initial, curriculum: catalog)
    let backup = try await store.exportBackup()
    try ProgressStore.installBackup(at: target, from: backup, curriculum: catalog)
    let opened = try ProgressStore(url: target, curriculum: catalog)
    #expect(await opened.snapshot() == initial)
    #expect(throws: JourneyError.invalidState) {
        try ProgressStore.installBackup(at: target, from: backup, curriculum: catalog)
    }
    #expect(try ProgressStore.validateBackup(ProgressStore.readBackup(at: target), curriculum: catalog) == initial)
}
@Test func curriculumRejectsAlteredChallengePayloadAndInvalidPendingAward() throws {
    let root = URL(fileURLWithPath: #filePath).deletingLastPathComponent()
        .deletingLastPathComponent().deletingLastPathComponent()
    let catalog = try Curriculum.load(Data(contentsOf: root.appendingPathComponent("Content/content.json")))
    let first = try #require(catalog.ordered(.social).first)
    var object = try #require(JSONSerialization.jsonObject(with: JSONEncoder().encode(first)) as? [String: Any])
    object["baseXP"] = first.baseXP == 1000 ? 999 : 1000
    let altered = try JSONDecoder().decode(Challenge.self, from: JSONSerialization.data(withJSONObject: object))
    #expect(!catalog.contains(altered))
    #expect(catalog.contains(first))
    var profile = try Profile(timezoneID: "Asia/Aqtobe", selectedPath: .social, preference: .standard)
    try profile.mutate(.social) { try $0.begin(altered, variant: .standard, today: 1, entitled: false) }
    #expect(throws: JourneyError.invalidState) { try catalog.validateHistory(profile) }
}

@Test func ordinaryStoreTransactionCannotReplaceWholeProfileWithEmptyHistory() async throws {
    let folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    defer { try? FileManager.default.removeItem(at: folder) }
    let url = folder.appendingPathComponent("progress.json")
    let empty = try Profile(timezoneID: "Asia/Aqtobe", selectedPath: .social, preference: .standard)
    let store = try ProgressStore(url: url, initial: empty)
    let first = try challenge(1)
    try await store.transaction { profile in
        try profile.mutate(.social) {
            try $0.begin(first, variant: .standard, today: 1, entitled: false)
            try $0.complete(first, today: 1, entitled: false)
        }
    }
    let committed = await store.snapshot()
    do {
        try await store.transaction { $0 = empty }
        Issue.record("Unexpectedly accepted a destructive ordinary transaction")
    } catch {
        #expect(error as? JourneyError == .invalidState)
    }
    #expect(await store.snapshot() == committed)
    let reopened = try ProgressStore(url: url)
    #expect(await reopened.snapshot() == committed)
}

@Test func boundedReaderNormalizesMissingFileWithoutCreatingIt() throws {
    let folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    let url = folder.appendingPathComponent("progress.json")
    do {
        _ = try ProgressStore.readBackup(at: url)
        Issue.record("Missing file unexpectedly opened")
    } catch let error as CocoaError {
        #expect(error.code == .fileReadNoSuchFile)
    }
    #expect(!FileManager.default.fileExists(atPath: folder.path))
}

@Test func explicitEraseRemovesOwnedFilesAndInvalidatesOldWriter() async throws {
    let folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    defer { try? FileManager.default.removeItem(at: folder) }
    let url = folder.appendingPathComponent("progress.json")
    let profile = try Profile(timezoneID: "Asia/Aqtobe", selectedPath: .social, preference: .standard)
    let store = try ProgressStore(url: url, initial: profile)
    let copy = folder.appendingPathComponent("progress-damaged-\(UUID().uuidString).json")
    let unrelated = folder.appendingPathComponent("unrelated.json")
    try Data("private copy".utf8).write(to: copy)
    try Data("keep".utf8).write(to: unrelated)
    try await store.eraseLocalData()
    #expect(!FileManager.default.fileExists(atPath: url.path))
    #expect(!FileManager.default.fileExists(atPath: copy.path))
    #expect(FileManager.default.fileExists(atPath: unrelated.path))
    do {
        try await store.transaction { $0.selectedPath = .speaking }
        Issue.record("An erased store accepted another write")
    } catch { #expect(error as? JourneyError == .unavailable) }
    do {
        _ = try await store.exportBackup()
        Issue.record("An erased store exported old data")
    } catch { #expect(error as? JourneyError == .unavailable) }
    try await store.eraseLocalData()
    #expect(!FileManager.default.fileExists(atPath: url.path))
}
@Test func eraseWorksOnUnreadablePrimaryAndMissingDirectory() throws {
    let folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    defer { try? FileManager.default.removeItem(at: folder) }
    let url = folder.appendingPathComponent("progress.json")
    try ProgressStore.eraseOwnedFiles(at: url)
    try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
    try Data("unreadable".utf8).write(to: url)
    try ProgressStore.eraseOwnedFiles(at: url)
    #expect(!FileManager.default.fileExists(atPath: url.path))
}
@Test func verifiedGracePeriodDoesNotOverrideRevocationOrUpgrade() {
    let now = Date(timeIntervalSince1970: 1000)
    let past = now.addingTimeInterval(-1)
    let future = now.addingTimeInterval(60)
    #expect(ProGrant(product: .monthly, expiration: past, gracePeriodExpiration: future).allowsAccess(at: now))
    #expect(!ProGrant(product: .monthly, expiration: past, gracePeriodExpiration: now).allowsAccess(at: now))
    #expect(!ProGrant(product: .monthly, expiration: past, revoked: true, gracePeriodExpiration: future).allowsAccess(at: now))
    #expect(!ProGrant(product: .monthly, expiration: past, upgraded: true, gracePeriodExpiration: future).allowsAccess(at: now))
    #expect(!ProGrant(product: .lifetime, expiration: nil, gracePeriodExpiration: future).allowsAccess(at: now))
}

@Test func curriculumIndexIsBoundedAndStable() throws {
    let root = URL(fileURLWithPath: #filePath).deletingLastPathComponent()
        .deletingLastPathComponent().deletingLastPathComponent()
    let curriculum = try Curriculum.load(Data(contentsOf: root.appendingPathComponent("Content/content.json")))
    for path in Path.allCases {
        #expect(curriculum.challenge(path: path, day: Int.min) == nil)
        #expect(curriculum.challenge(path: path, day: 0) == nil)
        #expect(curriculum.challenge(path: path, day: 61) == nil)
        #expect(curriculum.challenge(path: path, day: Int.max) == nil)
        for day in 1...60 {
            #expect(curriculum.challenge(path: path, day: day) == curriculum.ordered(path)[day - 1])
        }
    }
}
@Test func dailyTimeIsALastingDefault() throws {
    var p = PathProgress()
    for day in 1...3 {
        let c = try challenge(day)
        try p.begin(c, variant: .standard, today: day, entitled: false)
        try p.complete(c, today: day, entitled: false)
    }
    // Two minutes a day keeps suggesting the gentle version after the first step.
    #expect(p.recommendation(today: 4, preference: .gentle) == .gentle)
    #expect(p.recommendation(today: 4, preference: .standard) == .standard)
    #expect(p.recommendation(today: 4, preference: .stretch) == .standard)
}
@Test func restoreKeepsTheReplacedProgressAsARecoveryCopy() async throws {
    let folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    defer { try? FileManager.default.removeItem(at: folder) }
    let url = folder.appendingPathComponent("progress.json")
    let initial = try Profile(timezoneID: "Asia/Aqtobe", selectedPath: .social, preference: .standard)
    let store = try ProgressStore(url: url, initial: initial)
    let backup = try await store.exportBackup()
    try await store.transaction { $0.selectedPath = .speaking }
    let replaced = await store.snapshot()
    #expect(try await store.retainedRecoveryFiles().isEmpty)
    try await store.restoreBackup(backup)
    // The progress that was replaced survives as a copy, so a wrong restore can be undone.
    let copies = try await store.retainedRecoveryFiles()
    #expect(copies.count == 1)
    let kept = try ProgressStore.validateBackup(try await store.retainedRecoveryData(id: copies[0].id))
    #expect(kept == replaced)
    #expect(await store.snapshot() == initial)
    // Undo: restoring the copy brings the replaced progress back, and keeps another copy.
    try await store.restoreBackup(try await store.retainedRecoveryData(id: copies[0].id))
    #expect(await store.snapshot() == replaced)
    #expect(try await store.retainedRecoveryFiles().count == 2)
}

@Test func expandedCatalogKeepsEverySlotAndAwardStable() throws {
    let root = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
    let catalog = try Curriculum.load(Data(contentsOf: root.appendingPathComponent("Content/content.json")))
    let options = Path.allCases.flatMap { path in (1...60).flatMap { catalog.candidates(path: path, day: $0) } }
    #expect(options.count == 360)
    #expect(Set(options.map(\.id)).count == 360)
    #expect(options.allSatisfy { $0.supports(.gentle) && $0.supports(.alternative) })
    let alternateTips = Path.allCases.flatMap { path in
        (1...60).compactMap { catalog.candidates(path: path, day: $0).last?.proTip }
    }
    #expect(Set(alternateTips).count == 180)
    #expect(Set(options.map(\.proTip)).count == 360)
    #expect(Set(options.map(\.description)).count == 360)
    for path in Path.allCases {
        for day in 1...60 {
            let choices = catalog.candidates(path: path, day: day)
            #expect(choices.count == 2)
            #expect(choices.first?.baseXP == choices.last?.baseXP)
            #expect(choices.first?.difficulty == choices.last?.difficulty)
            #expect(Set((1...32).compactMap { catalog.offered(path: path, day: day, seed: UInt64($0))?.id }).count == 2)
        }
    }
}

@Test func variedExercisePersistsAcrossDeferralAndRestore() async throws {
    let root = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
    let catalog = try Curriculum.load(Data(contentsOf: root.appendingPathComponent("Content/content.json")))
    let folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    defer { try? FileManager.default.removeItem(at: folder) }
    let url = folder.appendingPathComponent("progress.json")
    let seed = try #require((1...32).map(UInt64.init).first { catalog.offered(path: .social, day: 1, seed: $0)?.id != 1 })
    let profile = try Profile(timezoneID: "Asia/Aqtobe", selectedPath: .social, preference: .standard, exerciseSeed: seed)
    let alternate = try #require(catalog.resolved(profile: profile, path: .social, day: 1))
    #expect(alternate.id != 1)
    let store = try ProgressStore(url: url, initial: profile, curriculum: catalog)
    try await store.transaction { state in
        try state.mutate(.social) { progress in
            try progress.begin(alternate, variant: .gentle, today: 10, entitled: false)
            progress.deferAttempt()
        }
    }
    let reopened = try ProgressStore(url: url, curriculum: catalog)
    let deferred = await reopened.snapshot()
    #expect(deferred.progress(for: .social).attempt == nil)
    #expect(catalog.resolved(profile: deferred, path: .social, day: 1) == alternate)
    try await reopened.transaction { state in
        try state.mutate(.social) { progress in
            try progress.begin(alternate, variant: .gentle, today: 11, entitled: false)
            _ = try progress.complete(alternate, today: 11, entitled: false)
        }
    }
    let backup = try await reopened.exportBackup()
    let restored = try ProgressStore.validateBackup(backup, curriculum: catalog)
    #expect(restored.exerciseSeed == seed)
    #expect(catalog.resolved(profile: restored, path: .social, day: 1) == alternate)
    #expect(restored.progress(for: .social).completedCount == 1)
    #expect(catalog.unusedExercises(profile: restored, path: .social).count == 119)
}

@Test func legacyAttemptSurvivesVarietyMigration() throws {
    let root = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
    let catalog = try Curriculum.load(Data(contentsOf: root.appendingPathComponent("Content/content.json")))
    var profile = try Profile(timezoneID: "Asia/Aqtobe", selectedPath: .social, preference: .standard)
    let original = try #require(catalog.challenge(path: .social, day: 1))
    try profile.mutate(.social) { try $0.begin(original, variant: .standard, today: 10, entitled: false) }
    profile.enableExerciseVariety(seed: 123)
    profile.enableExerciseVariety(seed: 999)
    try profile.mutate(.social) { $0.deferAttempt() }
    #expect(profile.exerciseSeed == 123)
    #expect(catalog.resolved(profile: profile, path: .social, day: 1) == original)
    try catalog.validateHistory(profile)
}

@Test func completionAndPhotoPublishTogetherAndRoundTrip() async throws {
    let root = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
    let catalog = try Curriculum.load(Data(contentsOf: root.appendingPathComponent("Content/content.json")))
    let folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    defer { try? FileManager.default.removeItem(at: folder) }
    let source = folder.appendingPathComponent("one/progress.json")
    let target = folder.appendingPathComponent("two/progress.json")
    let initial = try Profile(timezoneID: "Asia/Aqtobe", selectedPath: .social, preference: .standard)
    let store = try ProgressStore(url: source, initial: initial, curriculum: catalog)
    let first = try #require(catalog.challenge(path: .social, day: 1))
    try await store.transaction { state in
        try state.mutate(.social) { try $0.begin(first, variant: .standard, today: 10, entitled: false) }
    }
    let bytes = try jpegFixture()
    do {
        try await store.transactionWithPhoto(bytes) { state, id in
            try state.mutate(.social) {
                _ = try $0.complete(first, today: 10, entitled: false)
                try $0.reflect(challengeID: first.id, note: String(repeating: "x", count: 16_385))
                if let id { try $0.attachPhoto(challengeID: first.id, photoID: id) }
            }
        }
        Issue.record("Invalid reflection committed a step")
    } catch JourneyError.reflectionTooLong {}
    let pending = await store.snapshot()
    #expect(pending.progress(for: .social).completedCount == 0)
    #expect(pending.progress(for: .social).attempt != nil)
    try await store.transactionWithPhoto(bytes) { state, id in
        try state.mutate(.social) {
            _ = try $0.complete(first, today: 10, entitled: false)
            try $0.rate(challengeID: first.id, rating: .right)
            try $0.reflect(challengeID: first.id, note: "A useful moment")
            if let id { try $0.attachPhoto(challengeID: first.id, photoID: id) }
        }
    }
    let saved = await store.snapshot()
    let completion = try #require(saved.progress(for: .social).completions.first)
    let id = try #require(completion.photoID)
    #expect(completion.rating == .right)
    #expect(completion.reflection == "A useful moment")
    #expect(try Data(contentsOf: ProgressStore.photoURL(id: id, beside: source)) == bytes)
    let backup = try await store.exportBackup()
    try ProgressStore.installBackup(at: target, from: backup, curriculum: catalog)
    let opened = try ProgressStore(url: target, curriculum: catalog)
    #expect(await opened.snapshot() == saved)
    #expect(try Data(contentsOf: ProgressStore.photoURL(id: id, beside: target)) == bytes)
    var invalid = try #require(JSONSerialization.jsonObject(with: backup) as? [String: Any])
    invalid["photos"] = [String: String]()
    #expect(throws: JourneyError.invalidState) {
        try ProgressStore.validateBackup(JSONSerialization.data(withJSONObject: invalid), curriculum: catalog)
    }
    try await opened.eraseLocalData()
    #expect(!FileManager.default.fileExists(atPath: ProgressStore.photoURL(id: id, beside: target).path))
}

@Test func legacyPhotoMigrationUsesOnlyActualCompletedStep() async throws {
    let root = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
    let catalog = try Curriculum.load(Data(contentsOf: root.appendingPathComponent("Content/content.json")))
    let folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    defer { try? FileManager.default.removeItem(at: folder) }
    let url = folder.appendingPathComponent("progress.json")
    var initial = try Profile(timezoneID: "Asia/Aqtobe", selectedPath: .social, preference: .standard)
    let first = try #require(catalog.challenge(path: .social, day: 1))
    try initial.mutate(.social) {
        try $0.begin(first, variant: .standard, today: 10, entitled: false)
        _ = try $0.complete(first, today: 10, entitled: false)
    }
    struct Legacy: Encodable { let version = 1; let profile: Profile }
    let backup = try JSONEncoder().encode(Legacy(profile: initial))
    let photos = folder.appendingPathComponent("photos")
    try FileManager.default.createDirectory(at: photos, withIntermediateDirectories: true)
    let bytes = try jpegFixture(brightness: 0.7)
    try bytes.write(to: photos.appendingPathComponent("introvert-1.jpg"))
    try bytes.write(to: photos.appendingPathComponent("introvert-2.jpg"))
    try backup.write(to: url)
    let store = try ProgressStore(url: url, curriculum: catalog)
    let migrated = await store.snapshot()
    #expect(migrated.photoIDs.count == 1)
    let id = try #require(migrated.photoIDs.first)
    #expect(try Data(contentsOf: ProgressStore.photoURL(id: id, beside: url)) == bytes)
    try await store.restoreBackup(backup)
    let restored = await store.snapshot()
    #expect(restored.photoIDs.isEmpty)
    let recovery = try await store.retainedRecoveryFiles()
    let retained = try #require(recovery.first)
    let recoveryData = try await store.retainedRecoveryData(id: retained.id)
    try await store.restoreBackup(recoveryData)
    #expect(await store.snapshot() == migrated)
}

@Test func summitExtraPracticeLeavesJourneyUnchanged() throws {
    let root = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
    let catalog = try Curriculum.load(Data(contentsOf: root.appendingPathComponent("Content/content.json")))
    var profile = try Profile(timezoneID: "Asia/Aqtobe", selectedPath: .social, preference: .standard, exerciseSeed: 123)
    let first = try #require(catalog.candidates(path: .social, day: 1).last)
    #expect(throws: JourneyError.unavailable) {
        try RehearsalLibrary.extraPractice(challengeID: first.id, path: .social, profile: profile, curriculum: catalog)
    }
    for day in 1...60 {
        let next = try #require(catalog.resolved(profile: profile, path: .social, day: day))
        try profile.mutate(.social) {
            try $0.begin(next, variant: .standard, today: day, entitled: true)
            _ = try $0.complete(next, today: day, entitled: true)
        }
    }
    let before = profile
    let remaining = catalog.unusedExercises(profile: profile, path: .social)
    #expect(remaining.count == 60)
    let exercise = try #require(remaining.first)
    let script = try RehearsalLibrary.extraPractice(challengeID: exercise.id, path: .social, profile: profile, curriculum: catalog)
    #expect(script.steps.count == 1)
    #expect(profile == before)
}

@Test func pendingExerciseCannotBeDiscardedOrReassigned() throws {
    let root = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
    let catalog = try Curriculum.load(Data(contentsOf: root.appendingPathComponent("Content/content.json")))
    let choices = catalog.candidates(path: .social, day: 1)
    let primary = try #require(choices.first)
    let alternate = try #require(choices.last)
    var profile = try Profile(timezoneID: "Asia/Aqtobe", selectedPath: .social, preference: .standard)
    try profile.mutate(.social) { try $0.begin(primary, variant: .standard, today: 10, entitled: false) }
    try profile.mutate(.social) { $0.deferAttempt() }
    let before = profile
    #expect(throws: JourneyError.invalidState) {
        try profile.mutate(.social) { $0 = PathProgress(path: .social) }
    }
    #expect(throws: JourneyError.invalidState) {
        try profile.mutate(.social) {
            $0 = PathProgress(path: .social)
            try $0.begin(alternate, variant: .standard, today: 11, entitled: false)
        }
    }
    #expect(profile == before)
    try profile.mutate(.social) {
        try $0.begin(primary, variant: .standard, today: 11, entitled: false)
        _ = try $0.complete(primary, today: 11, entitled: false)
    }
    #expect(profile.progress(for: .social).completedCount == 1)
    #expect(profile.progress(for: .social).assignedChallengeID == nil)
}

@Test func queuedAndStaleInteractionRequestsCannotComplete() {
    var state = InteractionRequest()
    let queued = state.begin()
    state.cancel()
    #expect(!state.accepts(queued))
    let acceptedQueued = state.finish(queued)
    #expect(!acceptedQueued)
    #expect(!state.isActive)
    let old = state.begin()
    let latest = state.begin()
    let acceptedOld = state.finish(old)
    #expect(!acceptedOld)
    #expect(state.accepts(latest))
    let acceptedLatest = state.finish(latest)
    #expect(acceptedLatest)
    let acceptedTwice = state.finish(latest)
    #expect(!acceptedTwice)
    #expect(!state.isActive)
}

@Test func invalidOrOversizedJPEGNeverPublishesCompletion() async throws {
    let folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    defer { try? FileManager.default.removeItem(at: folder) }
    let url = folder.appendingPathComponent("progress.json")
    let first = try challenge(1)
    let initial = try Profile(timezoneID: "Asia/Aqtobe", selectedPath: .social, preference: .standard)
    let store = try ProgressStore(url: url, initial: initial)
    try await store.transaction { try $0.mutate(.social) { try $0.begin(first, variant: .standard, today: 10, entitled: false) } }
    let pending = await store.snapshot()
    for bad in [Data([0xff, 0xd8, 0x01, 0xff, 0xd9]), try jpegFixture(width: 1601, height: 1)] {
        await #expect(throws: JourneyError.invalidState) {
            try await store.transactionWithPhoto(bad) { profile, id in
                try profile.mutate(.social) {
                    _ = try $0.complete(first, today: 10, entitled: false)
                    if let id { try $0.attachPhoto(challengeID: first.id, photoID: id) }
                }
            }
        }
        #expect(await store.snapshot() == pending)
    }
    let valid = try jpegFixture()
    try await store.transactionWithPhoto(valid) { state, id in
        try state.mutate(.social) {
            _ = try $0.complete(first, today: 10, entitled: false)
            if let id { try $0.attachPhoto(challengeID: first.id, photoID: id) }
        }
    }
    let saved = await store.snapshot()
    let id = try #require(saved.photoIDs.first)
    let data = try await store.exportBackup()
    var envelope = try #require(JSONSerialization.jsonObject(with: data) as? [String: Any])
    for invalid in [Data([0xff, 0xd8, 0x00, 0xff, 0xd9]), try jpegFixture(width: 4801, height: 1)] {
        envelope["photos"] = [id.uuidString: invalid.base64EncodedString()]
        #expect(throws: JourneyError.invalidState) {
            try ProgressStore.validateBackup(JSONSerialization.data(withJSONObject: envelope))
        }
    }
}

@Test func restoreRepairsMissingAndCorruptPhotosWithoutOverwritingOriginalBytes() async throws {
    let folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    defer { try? FileManager.default.removeItem(at: folder) }
    let url = folder.appendingPathComponent("progress.json")
    let initial = try Profile(timezoneID: "Asia/Aqtobe", selectedPath: .social, preference: .standard)
    let store = try ProgressStore(url: url, initial: initial)
    let bytes = try jpegFixture()
    for day in 1...2 {
        let exercise = try challenge(day)
        try await store.transactionWithPhoto(bytes) { state, id in
            try state.mutate(.social) {
                try $0.begin(exercise, variant: .standard, today: day, entitled: false)
                _ = try $0.complete(exercise, today: day, entitled: false)
                if let id { try $0.attachPhoto(challengeID: exercise.id, photoID: id) }
            }
        }
    }
    let original = await store.snapshot()
    let first = original.photoIDs[0], second = original.photoIDs[1]
    let archive = try await store.exportBackup()
    let missing = ProgressStore.photoURL(id: first, beside: url)
    let corrupt = ProgressStore.photoURL(id: second, beside: url)
    try FileManager.default.removeItem(at: missing)
    let badBytes = Data([0, 1, 2])
    try badBytes.write(to: corrupt)

    let outcome = try await store.restoreBackup(archive)
    #expect(outcome.retainedLocalManifest)
    #expect(outcome.unavailablePhotoCount == 0)
    let restored = await store.snapshot()
    #expect(restored.progress(for: .social).completedCount == 2)
    #expect(restored.photoIDs[0] == first)
    #expect(restored.photoIDs[1] != second)
    #expect(try ProgressStore.readPhoto(id: restored.photoIDs[0], beside: url) == bytes)
    #expect(try ProgressStore.readPhoto(id: restored.photoIDs[1], beside: url) == bytes)
    #expect(try Data(contentsOf: corrupt) == badBytes)
    let copies = try await store.retainedRecoveryFiles()
    let local = try #require(copies.first(where: { $0.requiresLocalPhotos }))
    let localData = try await store.retainedRecoveryData(id: local.id)
    #expect(throws: JourneyError.invalidState) { try ProgressStore.validateBackup(localData) }
    let localOutcome = try await store.restoreRetainedCopy(id: local.id)
    #expect(!localOutcome.retainedLocalManifest)
    #expect(localOutcome.unavailablePhotoCount == 1)
    #expect(await store.snapshot() == original)
    let copiesAfter = try await store.retainedRecoveryFiles()
    let portable = try #require(copiesAfter.first(where: { !$0.requiresLocalPhotos }))
    _ = try await store.restoreRetainedCopy(id: portable.id)
    #expect(await store.snapshot() == restored)
    try await store.eraseLocalData()
    #expect(!FileManager.default.fileExists(atPath: corrupt.path))
    let remaining = try FileManager.default.contentsOfDirectory(atPath: folder.path)
    #expect(remaining.isEmpty)
}

@Test func failedPrimaryWriteLeavesAttemptAndRemovesStagedPhoto() async throws {
    let folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    defer { try? FileManager.default.removeItem(at: folder) }
    let url = folder.appendingPathComponent("progress.json")
    let initial = try Profile(timezoneID: "Asia/Aqtobe", selectedPath: .social, preference: .standard)
    let store = try ProgressStore(url: url, initial: initial)
    let first = try challenge(1)
    try await store.transaction { try $0.mutate(.social) { try $0.begin(first, variant: .standard, today: 10, entitled: false) } }
    let pending = await store.snapshot()
    let savedPrimary = folder.appendingPathComponent("saved-primary.json")
    try FileManager.default.moveItem(at: url, to: savedPrimary)
    try FileManager.default.createDirectory(at: url, withIntermediateDirectories: false)
    let bytes = try jpegFixture()
    do {
        try await store.transactionWithPhoto(bytes) { state, id in
            try state.mutate(.social) {
                _ = try $0.complete(first, today: 10, entitled: false)
                if let id { try $0.attachPhoto(challengeID: first.id, photoID: id) }
            }
        }
        Issue.record("Published completion despite primary write failure")
    } catch {}
    #expect(await store.snapshot() == pending)
    let photos = folder.appendingPathComponent("photos")
    #expect(try FileManager.default.contentsOfDirectory(atPath: photos.path).isEmpty)
    try FileManager.default.removeItem(at: url)
    try FileManager.default.moveItem(at: savedPrimary, to: url)
    let reopened = try ProgressStore(url: url)
    #expect(await reopened.snapshot() == pending)
}

// MARK: Version 1 photos

/// Pixel noise compresses badly, like a dark, grainy photo.
private func grainyJPEG(width: Int, height: Int, quality: Double) throws -> Data {
    var state: UInt32 = 7
    var pixels = [UInt8](repeating: 255, count: width * height * 4)
    for index in pixels.indices where index % 4 != 3 {
        state = state &* 1_664_525 &+ 1_013_904_223
        pixels[index] = UInt8(state >> 24)
    }
    let provider = try #require(CGDataProvider(data: Data(pixels) as CFData))
    let image = try #require(CGImage(width: width, height: height, bitsPerComponent: 8, bitsPerPixel: 32,
        bytesPerRow: width * 4, space: CGColorSpaceCreateDeviceRGB(),
        bitmapInfo: CGBitmapInfo(rawValue: CGImageAlphaInfo.noneSkipLast.rawValue),
        provider: provider, decode: nil, shouldInterpolate: false, intent: .defaultIntent))
    let data = NSMutableData()
    let destination = try #require(CGImageDestinationCreateWithData(data, UTType.jpeg.identifier as CFString, 1, nil))
    CGImageDestinationAddImage(destination, image, [kCGImageDestinationLossyCompressionQuality: quality] as CFDictionary)
    #expect(CGImageDestinationFinalize(destination))
    return data as Data
}

private func pixelSize(_ data: Data) throws -> CGSize {
    let source = try #require(CGImageSourceCreateWithData(data as CFData, nil))
    let image = try #require(CGImageSourceCreateImageAtIndex(source, 0, nil))
    return CGSize(width: image.width, height: image.height)
}

/// Writes a version 1 journey with one completed step per photo, as the older app left it.
private func writeVersionOne(photos: [Data], in folder: URL) throws -> URL {
    struct Legacy: Encodable { let version = 1; let profile: Profile }
    var profile = try Profile(timezoneID: "Asia/Aqtobe", selectedPath: .social, preference: .standard)
    let directory = folder.appendingPathComponent("photos")
    try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
    for (index, photo) in photos.enumerated() {
        let step = try challenge(index + 1)
        try profile.mutate(.social) {
            try $0.begin(step, variant: .standard, today: index + 1, entitled: true)
            _ = try $0.complete(step, today: index + 1, entitled: true)
        }
        try photo.write(to: directory.appendingPathComponent("introvert-\(step.id).jpg"))
    }
    let url = folder.appendingPathComponent("progress.json")
    try JSONEncoder().encode(Legacy(profile: profile)).write(to: url)
    return url
}

@Test func updateKeepsOversizedPhotosAndShrinksThem() async throws {
    let folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    defer { try? FileManager.default.removeItem(at: folder) }
    // A Pro Max screenshot was saved one pixel over 4800, and a grainy photo went past 8 MB.
    let screenshot = try jpegFixture(width: 2215, height: 4801)
    let grainy = try grainyJPEG(width: 4800, height: 3600, quality: 0.8)
    #expect(grainy.count > 8 * 1024 * 1024)
    let small = try jpegFixture()
    let damaged = Data(screenshot.prefix(screenshot.count / 2))
    let url = try writeVersionOne(photos: [screenshot, grainy, small, damaged], in: folder)
    let store = try ProgressStore(url: url)
    let completions = await store.snapshot().progress(for: .social).completions
    #expect(completions.count == 4)
    #expect(await store.legacyPhotoIssues == 1)
    #expect(completions[3].photoID == nil)
    for (completion, shape) in zip(completions, [CGSize(width: 2215, height: 4801), CGSize(width: 4800, height: 3600)]) {
        let data = try ProgressStore.readPhoto(id: #require(completion.photoID), beside: url)
        #expect(data.count <= ProgressStore.maximumNewPhotoBytes)
        let size = try pixelSize(data)
        #expect(max(size.width, size.height) <= 1600)
        #expect(abs(size.width / size.height - shape.width / shape.height) < 0.01)
    }
    // A photo already within the limits is not compressed a second time.
    #expect(try ProgressStore.readPhoto(id: #require(completions[2].photoID), beside: url) == small)
    // The originals stay on disk, untouched.
    let originals = folder.appendingPathComponent("photos")
    #expect(try Data(contentsOf: originals.appendingPathComponent("introvert-2.jpg")) == grainy)
    #expect(try Data(contentsOf: originals.appendingPathComponent("introvert-4.jpg")) == damaged)
}

@Test func manyOldPhotosStillFitInOneBackup() async throws {
    let folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    defer { try? FileManager.default.removeItem(at: folder) }
    let photo = try grainyJPEG(width: 3000, height: 2250, quality: 0.8)
    // Together the originals are well past what one backup can hold.
    #expect(photo.count * 14 > ProgressStore.maximumBackupBytes * 3 / 4)
    let url = try writeVersionOne(photos: Array(repeating: photo, count: 14), in: folder)
    let store = try ProgressStore(url: url)
    let updated = await store.snapshot()
    #expect(updated.photoIDs.count == 14)
    let backup = try await store.exportBackup()
    let other = folder.appendingPathComponent("restored/progress.json")
    let empty = try Profile(timezoneID: "Asia/Aqtobe", selectedPath: .social, preference: .standard)
    let restored = try ProgressStore(url: other, initial: empty)
    try await restored.restoreBackup(backup)
    #expect(await restored.snapshot() == updated)
}

private func bundledCurriculum() throws -> Curriculum {
    let root = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
    return try Curriculum.load(Data(contentsOf: root.appendingPathComponent("Content/content.json")))
}
private func practised(_ steps: [(Variant, DifficultyRating?)]) throws -> PathProgress {
    var progress = PathProgress()
    for (index, step) in steps.enumerated() {
        let item = try challenge(index + 1)
        try progress.begin(item, variant: step.0, today: index + 1, entitled: false)
        try progress.complete(item, today: index + 1, entitled: false)
        if let rating = step.1 { try progress.rate(challengeID: item.id, rating: rating) }
    }
    return progress
}
@Test func versionSuggestionSaysWhy() throws {
    func check(_ steps: [(Variant, DifficultyRating?)], after gap: Int = 1, time preference: StartingPreference = .standard,
               _ variant: Variant, _ reason: VersionSuggestion.Reason) throws {
        let progress = try practised(steps)
        #expect(progress.suggestion(today: steps.count + gap, preference: preference) == VersionSuggestion(variant: variant, reason: reason))
        #expect(progress.recommendation(today: steps.count + gap, preference: preference) == variant)
    }
    try check([], .standard, .usual)
    try check([], time: .gentle, .gentle, .dailyTime)
    try check([(.standard, .right)], .standard, .usual)
    // A break after full real-world practice suggests a gentle return.
    try check([(.standard, .easy), (.standard, .easy)], after: 2, .gentle, .returning)
    try check([(.standard, .hard)], .gentle, .feltHard)
    try check([(.gentle, .easy), (.gentle, .easy)], .standard, .feltEasy)
    try check([(.gentle, .easy), (.gentle, .easy)], time: .gentle, .gentle, .dailyTime)
    try check([(.standard, .hard), (.standard, nil)], .gentle, .recentHard)
    try check([(.standard, .easy), (.standard, nil), (.standard, .easy)], .standard, .usual)
    try check([(.gentle, .right)], .gentle, .stayingGentle)
    try check([(.gentle, .right), (.gentle, .right)], .standard, .gentleGoingWell)
    try check([(.gentle, .right), (.gentle, nil)], .gentle, .stayingGentle)
    // Two minutes a day was a choice, so "just right" doesn't argue with it.
    try check([(.gentle, .right), (.gentle, .right)], time: .gentle, .gentle, .dailyTime)
    // One private step stays private; two that went fine lead to the small real one, never the full step.
    try check([(.alternative, .easy)], .alternative, .stayingPrivate)
    try check([(.alternative, .easy), (.alternative, .easy)], .gentle, .privateGoingWell)
    try check([(.alternative, .right), (.alternative, .easy)], .gentle, .privateGoingWell)
    try check([(.alternative, .right), (.alternative, nil)], .alternative, .stayingPrivate)
    try check([(.standard, .easy), (.alternative, .easy)], .alternative, .stayingPrivate)
    try check([(.alternative, .hard)], .alternative, .stayingPrivate)
    try check([(.alternative, .easy)], time: .gentle, .alternative, .stayingPrivate)
    try check([(.alternative, .easy)], after: 3, .alternative, .returningPrivate)
    try check([(.alternative, .easy), (.alternative, .easy)], after: 3, .alternative, .returningPrivate)
    try check([(.alternative, .right), (.alternative, .right)], time: .gentle, .gentle, .privateGoingWell)
    try check([(.alternative, .easy), (.alternative, .hard)], .alternative, .stayingPrivate)
    try check([(.alternative, .easy), (.gentle, .easy)], .gentle, .stayingGentle)
}
@Test func privatePracticeRatedVeryNervousWithoutDifficultyRatingStaysPrivate() throws {
    var progress = try practised([(.alternative, nil)])
    let last = try #require(progress.completions.last)
    try progress.recordNerves(challengeID: last.challengeID, felt: .very)
    #expect(progress.suggestion(today: 2, preference: .standard) == VersionSuggestion(variant: .alternative, reason: .stayingPrivate))
}

@Test func adaptiveSuggestionPreservesExplicitUnfinishedChoiceAndIgnoresFutureEvidence() throws {
    var progress = try practised([(.standard, .hard)])
    let next = try challenge(2)
    try progress.begin(next, variant: .alternative, today: 2, entitled: false)
    #expect(progress.suggestion(today: 2, preference: .standard).reason == .continuingChoice)
    #expect(progress.suggestion(today: 5, preference: .gentle) == VersionSuggestion(variant: .alternative, reason: .continuingChoice))
    #expect(progress.suggestion(today: 0, preference: .standard) == VersionSuggestion(variant: .standard, reason: .usual))
    progress.deferAttempt()
    #expect(progress.suggestion(today: 5, preference: .standard) == VersionSuggestion(variant: .gentle, reason: .returning))
    #expect(progress.completedCount == 1)
}

@Test func onboardingExplicitSwapSurvivesInitialWriteWithOrWithoutAttempt() async throws {
    let curriculum = try bundledCurriculum()
    let now = try date("2026-12-28T19:01:00Z")
    for path in Path.allCases {
        for seed in [nil, UInt64(42)] as [UInt64?] {
            let offered = try #require(curriculum.offered(path: path, day: 1, seed: seed))
            let other = try #require(curriculum.candidates(path: path, day: 1).first { $0.id != offered.id })
            for variant in [nil, Variant.alternative] as [Variant?] {
                let profile = try Profile.startingJourney(timezoneID: "Asia/Aqtobe", selectedPath: path,
                    preference: .gentle, preferredSituation: nil, exerciseSeed: seed, preview: other,
                    variant: variant, expected: variant == nil ? nil : .quite, useOtherExercise: true,
                    curriculum: curriculum, now: now)
                let folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
                defer { try? FileManager.default.removeItem(at: folder) }
                let url = folder.appendingPathComponent("progress.json")
                _ = try ProgressStore(url: url, initial: profile, curriculum: curriculum)
                let opened = try ProgressStore(url: url, curriculum: curriculum)
                let snapshot = await opened.snapshot()
                #expect(snapshot == profile)
                #expect(curriculum.resolved(profile: snapshot, path: path, day: 1) == other)
                let progress = snapshot.progress(for: path)
                #expect(progress.attempt?.variant == variant)
                #expect(progress.attempt?.expected == (variant == nil ? nil : .quite))
                #expect(progress.completedCount == 0 && progress.xp == 0)
            }
            #expect(throws: JourneyError.unavailable) {
                try Profile.startingJourney(timezoneID: "Asia/Aqtobe", selectedPath: path,
                    preference: .standard, preferredSituation: nil, exerciseSeed: seed, preview: offered,
                    variant: nil, useOtherExercise: true, curriculum: curriculum, now: now)
            }
        }
    }
}

@Test func otherExerciseSwapsBackAndIsSettledByStarting() throws {
    let curriculum = try bundledCurriculum()
    var profile = try Profile(timezoneID: "Asia/Aqtobe", selectedPath: .social, preference: .standard, exerciseSeed: 7)
    let first = try #require(curriculum.resolved(profile: profile, path: .social, day: 1))
    let other = try #require(curriculum.otherExercise(profile: profile, path: .social))
    #expect(first.id != other.id && first.day == other.day)
    let speaking = curriculum.resolvedOrder(profile: profile, path: .speaking)
    let later = curriculum.resolvedOrder(profile: profile, path: .social).dropFirst()
    try profile.swapNextExercise(path: .social, curriculum: curriculum)
    #expect(curriculum.resolved(profile: profile, path: .social, day: 1) == other)
    // Only this step changes, and the choice survives saving.
    #expect(curriculum.resolvedOrder(profile: profile, path: .speaking) == speaking)
    #expect(curriculum.resolvedOrder(profile: profile, path: .social).dropFirst() == later)
    let reopened = try JSONDecoder().decode(Profile.self, from: JSONEncoder().encode(profile))
    #expect(reopened == profile)
    try profile.swapNextExercise(path: .social, curriculum: curriculum)
    #expect(curriculum.resolved(profile: profile, path: .social, day: 1) == first)
    #expect(profile.swappedDay(for: .social) == nil)
    try profile.swapNextExercise(path: .social, curriculum: curriculum)
    try profile.mutate(.social) { try $0.begin(other, variant: .standard, today: 1, entitled: false) }
    #expect(curriculum.otherExercise(profile: profile, path: .social) == nil)
    #expect(throws: JourneyError.unavailable) { try profile.swapNextExercise(path: .social, curriculum: curriculum) }
    try profile.mutate(.social) { $0.deferAttempt() }
    #expect(throws: JourneyError.unavailable) { try profile.swapNextExercise(path: .social, curriculum: curriculum) }
    try profile.mutate(.social) {
        try $0.begin(other, variant: .standard, today: 1, entitled: false)
        try $0.complete(other, today: 1, entitled: false)
    }
    // The finished step keeps its exercise; the next one starts from its usual offer.
    #expect(curriculum.resolved(profile: profile, path: .social, day: 1) == other)
    #expect(curriculum.resolved(profile: profile, path: .social, day: 2) == later.first)
}
@Test func rehearsalGoesWithTodaysStep() throws {
    let curriculum = try bundledCurriculum()
    var profile = try Profile(timezoneID: "Asia/Aqtobe", selectedPath: .assertiveness, preference: .standard, preferredSituation: .call)
    let turn = try #require(curriculum.challenge(path: .assertiveness, day: 36))
    let matched = try RehearsalLibrary.recommendation(for: profile, today: 1, step: turn)
    #expect(matched.script.situation == .group && matched.step == turn)
    // No step ahead today: the situation they chose.
    let chosen = try RehearsalLibrary.recommendation(for: profile, today: 1)
    #expect(chosen.script.situation == .call && chosen.reason == .preferredSituation && chosen.step == nil)
    // A short part when gentle, still on the step's subject.
    profile.preference = .gentle
    let short = try RehearsalLibrary.recommendation(for: profile, today: 1, step: turn)
    #expect(short.script.steps.count == 1 && short.script.situation == .group && short.reason == .gentlerPractice)
}

@Test func personIsTidiedCheckedAndAbsentInOlderFiles() throws {
    var profile = try Profile(timezoneID: "UTC", selectedPath: .social, preference: .standard)
    let before = try JSONEncoder().encode(profile)
    #expect(!String(decoding: before, as: UTF8.self).contains("person"))
    #expect(try JSONDecoder().decode(Profile.self, from: before).person.isEmpty)
    try profile.setPerson(Person(name: "  Sam \n Lee ", goal: "   "))
    #expect(profile.person.name == "Sam Lee" && profile.person.goal == nil)
    #expect(try JSONDecoder().decode(Profile.self, from: JSONEncoder().encode(profile)) == profile)
    let kept = profile
    #expect(throws: JourneyError.invalidState) { try profile.setPerson(Person(name: String(repeating: "a", count: 41))) }
    #expect(throws: JourneyError.invalidState) { try profile.setPerson(Person(goal: String(repeating: "a", count: 61))) }
    #expect(profile == kept)
    try profile.setPerson(Person())
    #expect(try JSONEncoder().encode(profile).count == before.count)
}

@Test func portraitIsBackedUpReplacedRemovedAndErased() async throws {
    let folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    let other = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    defer { try? FileManager.default.removeItem(at: folder); try? FileManager.default.removeItem(at: other) }
    let source = folder.appendingPathComponent("progress.json"), target = other.appendingPathComponent("progress.json")
    let root = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
    let catalog = try Curriculum.load(Data(contentsOf: root.appendingPathComponent("Content/content.json")))
    let initial = try Profile(timezoneID: "UTC", selectedPath: .social, preference: .standard)
    let store = try ProgressStore(url: source, initial: initial, curriculum: catalog)
    let bytes = try jpegFixture()
    try await store.setPerson(name: "Sam", goal: "Speak up", portrait: .replace(bytes))
    let first = try #require(await store.snapshot().person.photoID)
    #expect(try ProgressStore.readPhoto(id: first, beside: source) == bytes)
    // Editing the words keeps the picture.
    try await store.setPerson(name: "Sam", goal: "", portrait: .keep)
    #expect(await store.snapshot().person == Person(name: "Sam", photoID: first))
    // A backup carries it to another phone.
    let backup = try await store.exportBackup()
    try ProgressStore.installBackup(at: target, from: backup, curriculum: catalog)
    #expect(try ProgressStore.readPhoto(id: first, beside: target) == bytes)
    // A bad picture changes nothing.
    await #expect(throws: (any Error).self) { try await store.setPerson(name: "Other", goal: "", portrait: .replace(Data([1, 2]))) }
    #expect(await store.snapshot().person.name == "Sam")
    #expect(FileManager.default.fileExists(atPath: ProgressStore.photoURL(id: first, beside: source).path))
    // Replacing or removing deletes the old file.
    try await store.setPerson(name: "Sam", goal: "", portrait: .replace(bytes))
    let second = try #require(await store.snapshot().person.photoID)
    #expect(second != first && !FileManager.default.fileExists(atPath: ProgressStore.photoURL(id: first, beside: source).path))
    try await store.setPerson(name: "Sam", goal: "", portrait: .remove)
    #expect(await store.snapshot().person.photoID == nil)
    #expect(!FileManager.default.fileExists(atPath: ProgressStore.photoURL(id: second, beside: source).path))
    // Restoring brings the backed-up picture back; erasing leaves nothing.
    try await store.restoreBackup(backup)
    let restored = try #require(await store.snapshot().person.photoID)
    #expect(try ProgressStore.readPhoto(id: restored, beside: source) == bytes)
    try await store.eraseLocalData()
    #expect(!FileManager.default.fileExists(atPath: ProgressStore.photoURL(id: restored, beside: source).path))
}
