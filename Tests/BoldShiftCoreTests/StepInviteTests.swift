import Foundation
import Testing
@testable import BoldShiftCore

struct StepInviteTests {
    private func curriculum() throws -> Curriculum {
        let root = URL(filePath: #filePath).deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
        return try Curriculum.load(Data(contentsOf: root.appending(path: "Content/content.json")))
    }

    @Test func aLinkNamesOneStepAndNothingElse() throws {
        let site = try #require(URL(string: "https://example.com"))
        let url = try #require(StepInvite(stepID: 12).url(on: site))
        #expect(url.absoluteString == "https://example.com/with?step=12")
        #expect(StepInvite(url: url) == StepInvite(stepID: 12))
        #expect(StepInvite(stepID: 12).url(on: nil) == nil)
    }

    @Test(arguments: ["boldshift://with", "boldshift://with?step=", "boldshift://with?step=-4", "boldshift://with?step=abc",
                      "boldshift://step?step=12", "https://example.com/other?step=12", "http://example.com/with?step=12"])
    func otherLinksAreNotInvitations(_ link: String) throws {
        #expect(StepInvite(url: try #require(URL(string: link))) == nil)
    }

    @Test func aFriendCanDoAnyStepOfAClimbButNotAnEventsStep() throws {
        let curriculum = try curriculum()
        for path in Path.allCases {
            for day in 1...60 {
                for step in curriculum.candidates(path: path, day: day) {
                    #expect(curriculum.shared(StepInvite(stepID: step.id)) == step)
                    // Someone new starts with a line of the same kind.
                    #expect(curriculum.firstStep(for: RehearsalLibrary.situation(for: step)) != nil)
                }
            }
        }
        let event = try #require(curriculum.eventsByID.keys.first)
        #expect(curriculum.shared(StepInvite(stepID: event)) == nil)
        #expect(curriculum.shared(StepInvite(stepID: 999_999)) == nil)
    }

    @Test func settingUpWithAFriendSavesBothInOneFile() throws {
        let curriculum = try curriculum()
        let step = try #require(curriculum.shared(StepInvite(stepID: 12)))
        var profile = try Profile.startingFirstStep(timezoneID: "Europe/Madrid", exerciseSeed: nil,
                                                    situation: RehearsalLibrary.situation(for: step), line: 0, variant: .standard,
                                                    done: true, curriculum: curriculum, now: .now)
        let today = try DayPolicy(timezoneID: "Europe/Madrid").ordinal(at: .now)
        try profile.joinFriend(step, path: profile.selectedPath, today: today, entitled: false)
        try profile.validate()
        #expect(profile.openChallenges.map(\.title) == [step.title])
        #expect(profile.progress(for: profile.selectedPath).completedCount == 1)
    }

    @Test func aFriendsStepLeavesTheirOwnFreeChallengeOpen() throws {
        let curriculum = try curriculum()
        let step = try #require(curriculum.shared(StepInvite(stepID: 12)))
        let other = try #require(curriculum.shared(StepInvite(stepID: 1012)))
        var profile = try Profile(timezoneID: "Europe/Madrid", selectedPath: .social, preference: .standard)
        try profile.joinFriend(step, path: .social, today: 5, entitled: false)
        #expect(profile.openChallenges.first?.isFromFriend == true)
        #expect(profile.canAddChallenge(entitled: false))
        try profile.addOwnChallenge(kind: .call, words: "the bank", path: .social, today: 5, entitled: false)
        #expect(!profile.canAddChallenge(entitled: false))
        // One friend's step at a time without Pro, and never the same one twice.
        #expect(throws: JourneyError.locked) { try profile.joinFriend(other, path: .social, today: 5, entitled: false) }
        #expect(throws: JourneyError.invalidPractice) { try profile.joinFriend(step, path: .social, today: 5, entitled: true) }
        try profile.joinFriend(other, path: .social, today: 5, entitled: true)
        try profile.validate()
        let read = try JSONDecoder().decode(Profile.self, from: JSONEncoder().encode(profile))
        #expect(read.openChallenges.compactMap(\.friendStepID) == [12, 1012])
    }

    /// Written before a friend's step was told apart: it stays, as one of their own.
    @Test func anOlderChallengeHasNoFriend() throws {
        let old = Data(#"{"id":"6F9619FF-8B86-D011-B42D-00C04FC964FF","path":"introvert","title":"Return the jacket","createdDay":5,"kind":"other"}"#.utf8)
        let item = try JSONDecoder().decode(PersonalPractice.self, from: old)
        #expect(!item.isFromFriend && item.isOpen)
    }
}
