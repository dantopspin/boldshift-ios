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
        try profile.addOwnChallenge(kind: .other, words: step.title, path: profile.selectedPath, today: today, entitled: false)
        try profile.validate()
        #expect(profile.openChallenges.map(\.title) == [step.title])
        #expect(profile.progress(for: profile.selectedPath).completedCount == 1)
    }
}
