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
    #expect(value.progress(for: .social).suggestion(today: 101, preference: .standard) == VersionSuggestion(variant: .gentle, reason: .feltHard))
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
