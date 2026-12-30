import Foundation
import Testing
@testable import BoldShiftCore

@Test func rehearsalLibraryHasThreePartsForEverySituation() throws {
    var ids = Set<String>()
    for situation in PracticeSituation.allCases {
        let script = try RehearsalLibrary.script(for: situation)
        #expect(script.situation == situation)
        #expect(script.steps.count == 3)
        #expect(script.steps[0].format.choices.count == 3)
        #expect(script.steps[1].format.choices.count == 2)
        #expect(script.steps[2].format == .guidedPractice)
        let inserted = ids.insert(script.id).inserted
        #expect(inserted)
    }
}
@Test func rehearsalFeedbackRetryAndStaleActionAreExplicit() throws {
    var session = RehearsalSession(script: try RehearsalLibrary.script(for: .boundary))
    let initial = session.token
    #expect(!session.canSubmit)
    #expect(throws: RehearsalError.unavailableAction) { try session.submit(expected: initial) }
    #expect(throws: RehearsalError.invalidChoice) { try session.select("unknown", expected: initial) }
    #expect(session.token == initial)
    try session.select("decline", expected: initial)
    #expect(session.canSubmit)
    #expect(session.perspective == nil)
    #expect(throws: RehearsalError.staleAction) { try session.submit(expected: initial) }
    let selected = session.token
    try session.submit(expected: selected)
    #expect(session.perspective != nil)
    #expect(session.expression == .encouraging)
    #expect(session.completedParts == 0)
    let feedback = session.token
    try session.exploreAnotherResponse(expected: feedback)
    #expect(session.selectedChoice == nil)
    #expect(throws: RehearsalError.staleAction) { try session.continueAfterFeedback(expected: feedback) }
    let retry = session.token
    try session.select("negotiate", expected: retry)
    let retrySelected = session.token
    try session.submit(expected: retrySelected)
    let retryFeedback = session.token
    try session.continueAfterFeedback(expected: retryFeedback)
    #expect(session.completedParts == 1)
}
@Test func rehearsalCompletesWithoutMutatingJourneyAndRejectsDuplicateFinish() throws {
    let profile = try Profile(timezoneID: "Asia/Aqtobe", selectedPath: .social, preference: .standard)
    var session = RehearsalSession(script: try RehearsalLibrary.script(for: .conversation))
    for index in 0..<2 {
        let step = try #require(session.currentStep)
        let choice = try #require(step.format.choices.first)
        let a = session.token
        try session.select(choice.id, expected: a)
        let b = session.token
        try session.submit(expected: b)
        let c = session.token
        try session.continueAfterFeedback(expected: c)
        #expect(session.completedParts == index + 1)
    }
    #expect(session.canSubmit)
    let final = session.token
    try session.submit(expected: final)
    #expect(session.phase == .completed)
    #expect(session.expression == .celebrating)
    #expect(session.completedParts == 3)
    #expect(throws: RehearsalError.staleAction) { try session.submit(expected: final) }
    #expect(profile.progress(for: .social).completedCount == 0)
}
@Test func rehearsalCancelAndForeignSessionTokenCannotAdvance() throws {
    let script = try RehearsalLibrary.script(for: .call)
    var first = RehearsalSession(script: script)
    let other = RehearsalSession(script: script)
    #expect(throws: RehearsalError.staleAction) { try first.select("direct", expected: other.token) }
    let token = first.token
    try first.end(expected: token)
    #expect(first.phase == .ended)
    #expect(first.currentStep == nil)
    let ended = first.token
    #expect(throws: RehearsalError.unavailableAction) { try first.submit(expected: ended) }
}
@Test func invalidRehearsalScriptRejectsDuplicateChoicesAndEmptySteps() throws {
    let choice = RehearsalChoice(id: "a", text: "A", perspective: "Context")
    let invalid = RehearsalStep(id: "one", prompt: "Prompt", format: .dialogue([choice, choice]))
    #expect(throws: RehearsalError.invalidScript) {
        try RehearsalScript(id: "bad", situation: .call, title: "Bad", steps: [invalid])
    }
    #expect(throws: RehearsalError.invalidScript) {
        try RehearsalScript(id: "empty", situation: .call, title: "Empty", steps: [])
    }
}
private func rehearsalTestChallenge(_ day: Int, path: Path = .social) throws -> Challenge {
    let data: [String: Any] = ["id": day, "day": day, "title": "Practice", "description": "Practice privately",
        "difficulty": "easy", "baseXP": 50, "category": "practice", "proTip": "Take your time",
        "path": path.rawValue, "gentle": "Gentle practice", "alternative": "Private practice"]
    return try JSONDecoder().decode(Challenge.self, from: JSONSerialization.data(withJSONObject: data))
}
@Test func revisitSuggestionsOnlyUseExplicitHardRatingsAndDoNotModifyProgress() throws {
    var progress = PathProgress()
    for day in 1...6 {
        let challenge = try rehearsalTestChallenge(day)
        try progress.begin(challenge, variant: .standard, today: day, entitled: false)
        _ = try progress.complete(challenge, today: day, entitled: false)
        if day != 2 { try progress.rate(challengeID: challenge.id, rating: day == 6 ? .right : .hard) }
    }
    let before = progress
    #expect(progress.hardRevisits(today: 6).map(\.challengeID) == [5,4,3,1])
    #expect(progress.suggestedRevisits(today: 6).map(\.challengeID) == [4,3])
    #expect(progress.hardRevisits(today: 3).map(\.challengeID) == [3,1])
    #expect(progress.suggestedRevisits(today: 8) != progress.suggestedRevisits(today: 9))
    #expect(progress.suggestedRevisits(today: Int.max).isEmpty)
    let item = try #require(progress.hardRevisits(today: 8).first)
    var preferences = RevisitPreferences()
    let postponed = preferences.choose(.postpone, step: item, progress: progress, today: 8)
    #expect(postponed)
    #expect(preferences.isSuppressed(item, today: 14))
    #expect(!preferences.isSuppressed(item, today: 15))
    let hidden = preferences.choose(.hide, step: item, progress: progress, today: 15)
    #expect(hidden)
    #expect(!progress.suggestedRevisits(today: 30, preferences: preferences).contains(item))
    #expect(progress.hardRevisits(today: 30).contains(item))
    let wrongPath = preferences.choose(.hide, step: item, progress: PathProgress(path: .speaking), today: 15)
    #expect(!wrongPath)
    let notYetEarned = preferences.choose(.hide, step: item, progress: progress, today: 4)
    #expect(!notYetEarned)
    #expect(RevisitPreferences.read(try JSONEncoder().encode(preferences)) == preferences)
    #expect(RevisitPreferences.read(Data(repeating: 0, count: 32_769)) == RevisitPreferences())
    preferences.reset(path: .speaking)
    #expect(preferences.hasChoices(for: .social))
    preferences.reset(path: .social)
    #expect(!preferences.hasChoices(for: .social))
    #expect(progress == before)
}

@Test func copiedSessionCannotAcceptActionFromDivergentRevision() throws {
    var first = RehearsalSession(script: try RehearsalLibrary.script(for: .boundary))
    var second = first
    try first.select("decline", expected: first.token)
    try second.select("negotiate", expected: second.token)
    let foreign = second.token
    #expect(throws: RehearsalError.staleAction) { try first.submit(expected: foreign) }
}
@Test func recommendationUsesExplicitPreferencesAndDoesNotChangeProfile() throws {
    var profile = try Profile(timezoneID: "Asia/Aqtobe", selectedPath: .speaking, preference: .standard)
    let initial = try RehearsalLibrary.recommendation(for: profile)
    #expect(initial.reason == .pathDefault)
    #expect(initial.script.situation == .presentation)
    profile.preferredSituation = .call
    let preferred = try RehearsalLibrary.recommendation(for: profile)
    #expect(preferred.reason == .preferredSituation)
    #expect(preferred.script.situation == .call)
    profile.preference = .gentle
    let original = profile
    let gentle = try RehearsalLibrary.recommendation(for: profile)
    #expect(gentle.reason == .gentlerPractice)
    #expect(gentle.script.steps.count == 1)
    #expect(gentle.script.situation == .call)
    #expect(profile == original)
}
@Test func revisitRequiresEarnedCanonicalStep() throws {
    let root = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
    let curriculum = try Curriculum.load(Data(contentsOf: root.appendingPathComponent("Content/content.json")))
    var profile = try Profile(timezoneID: "Asia/Aqtobe", selectedPath: .social, preference: .standard)
    let first = try #require(curriculum.challenge(path: .social, day: 1))
    #expect(throws: JourneyError.unavailable) {
        try RehearsalLibrary.revisit(challengeID: first.id, path: .social, profile: profile, curriculum: curriculum)
    }
    try profile.mutate(.social) {
        try $0.begin(first, variant: .standard, today: 1, entitled: false)
        _ = try $0.complete(first, today: 1, entitled: false)
    }
    let before = profile
    let script = try RehearsalLibrary.revisit(challengeID: first.id, path: .social, profile: profile, curriculum: curriculum)
    #expect(script.steps.count == 1)
    #expect(script.steps.first?.prompt == first.text(for: .alternative))
    #expect(profile == before)
}

@Test func contextualDialogueFollowsConfirmedChoiceAndRetryDoesNotAdvance() throws {
    let script = try RehearsalLibrary.script(for: .conversation)
    var session = RehearsalSession(script: script)
    try session.select("greet", expected: session.token)
    try session.submit(expected: session.token)
    try session.exploreAnotherResponse(expected: session.token)
    try session.select("wait", expected: session.token)
    try session.submit(expected: session.token)
    try session.continueAfterFeedback(expected: session.token)
    #expect(session.currentStep?.prompt.contains("No need to continue") == true)
    #expect(session.completedParts == 1)
    #expect(session.currentStep?.format.choices.first?.text == "I'll give them space.")
    try session.select("reply1", expected: session.token)
    try session.submit(expected: session.token)
    try session.exploreAnotherResponse(expected: session.token)
    #expect(session.currentStep?.prompt.contains("No need to continue") == true)
}
@Test func allContextualRepliesValidate() throws {
    for situation in PracticeSituation.allCases {
        let script = try RehearsalLibrary.script(for: situation)
        for choice in script.steps[0].format.choices {
            var session = RehearsalSession(script: script)
            try session.select(choice.id, expected: session.token)
            try session.submit(expected: session.token)
            try session.continueAfterFeedback(expected: session.token)
            let reply = try #require(script.steps[1].replies[choice.id])
            #expect(session.currentStep?.prompt == reply.prompt)
            #expect(session.currentStep?.format.choices == reply.choices)
        }
    }
}
@Test func incompleteReplyMappingIsRejected() throws {
    let base = try RehearsalLibrary.script(for: .conversation)
    let original = base.steps[1]
    var replies = original.replies
    replies.removeValue(forKey: "wait")
    let step = RehearsalStep(id: original.id, prompt: original.prompt, format: original.format, replies: replies)
    #expect(throws: RehearsalError.invalidScript) {
        try RehearsalScript(id: "bad", situation: .conversation, title: "Bad", steps: [base.steps[0], step])
    }
}

@Test func prepareLibraryHasThirtySixUniqueScenariosAndQuickModes() throws {
    var fullIDs = Set<String>()
    var quickIDs = Set<String>()
    for situation in PracticeSituation.allCases {
        let scenarios = try PrepareLibrary.scenarios(for: situation)
        #expect(scenarios.count == 6)
        #expect(scenarios.first?.script == (try RehearsalLibrary.script(for: situation)))
        for scenario in scenarios {
            let quick = try scenario.quickScript()
            #expect(scenario.situation == situation)
            #expect(!scenario.cue.isEmpty)
            #expect(scenario.script.steps.count == 3)
            #expect(quick.steps.count == 1)
            #expect(quick.steps.first == scenario.script.steps.first)
            #expect(fullIDs.insert(scenario.id).inserted)
            #expect(quickIDs.insert(quick.id).inserted)
        }
    }
    #expect(fullIDs.count == 36)
    #expect(quickIDs.count == 36)
    #expect(fullIDs.isDisjoint(with: quickIDs))
}

/// The existing scenario IDs stay reachable, and every authored follow-up explains
/// its own response rather than emitting the same generic feedback for every branch.
@Test func curatedPrepareFeedbackIsSpecificAndOriginalIDsRemainReachable() throws {
    let originalAndNew: Set<String> = [
        "conversation.first-meeting", "conversation.reconnect", "conversation.keep-going",
        "group.meeting", "group.disagreement", "group.missed-it",
        "call.appointment", "call.clarification", "call.message",
        "presentation.opening", "presentation.questions", "presentation.lost-place",
        "boundary.extra-request", "boundary.feedback", "boundary.middle-way",
        "interview.introduction", "interview.questions", "interview.setback",
        "conversation.leave-chat", "conversation.quiet-moment", "group.interrupted",
        "group.ask-help", "call.call-back", "call.written-details",
        "presentation.shorter-talk", "presentation.tech-problem", "boundary.time-to-decide",
        "boundary.change-plans", "interview.no-experience", "interview.clarify-question"
    ]
    var found = Set<String>()
    var explanations = Set<String>()
    for situation in PracticeSituation.allCases {
        for scenario in try PrepareLibrary.scenarios(for: situation).dropFirst() {
            let script = scenario.script
            let id = String(script.id.dropFirst("prepare.".count).dropLast(".v1".count))
            #expect(script.id == "prepare.\(id).v1")
            #expect(found.insert(id).inserted)
            let opening = script.steps[0]
            let follow = script.steps[1]
            #expect(opening.format.choices.map(\.id) == ["first", "second"])
            #expect(Set(follow.replies.keys) == Set(["first", "second"]))
            for choice in opening.format.choices {
                let branch = try #require(follow.replies[choice.id])
                #expect(branch.choices.map(\.id) == ["reply1", "reply2"])
                #expect(Set(branch.choices.map(\.text)).count == 2)
                for response in branch.choices {
                    #expect(!response.perspective.contains("This offers another possible direction"))
                    #expect(!response.perspective.contains("This keeps the exchange focused"))
                    #expect(explanations.insert(response.perspective).inserted)
                }
            }
        }
    }
    #expect(found == originalAndNew)
    #expect(explanations.count == 120)
}

@Test func everyPrepareOpeningAndFollowUpCanCompleteWithoutRewards() throws {
    for situation in PracticeSituation.allCases {
        for scenario in try PrepareLibrary.scenarios(for: situation) {
            for opening in scenario.script.steps[0].format.choices {
                var selected = RehearsalSession(script: scenario.script)
                try selected.select(opening.id, expected: selected.token)
                try selected.submit(expected: selected.token)
                try selected.continueAfterFeedback(expected: selected.token)
                let branch = try #require(scenario.script.steps[1].replies[opening.id])
                #expect(selected.currentStep?.prompt == branch.prompt)
                #expect(selected.currentStep?.format.choices == branch.choices)
                for response in branch.choices {
                    var session = selected
                    try session.select(response.id, expected: session.token)
                    try session.submit(expected: session.token)
                    #expect(session.perspective == response.perspective)
                    let feedback = session.token
                    try session.exploreAnotherResponse(expected: feedback)
                    #expect(session.completedParts == 1)
                    #expect(session.currentStep?.format.choices == branch.choices)
                    #expect(session.selectedChoice == nil)
                    #expect(throws: RehearsalError.staleAction) { try session.continueAfterFeedback(expected: feedback) }
                    try session.select(response.id, expected: session.token)
                    try session.submit(expected: session.token)
                    try session.continueAfterFeedback(expected: session.token)
                    #expect(session.currentStep?.format == .guidedPractice)
                    let token = session.token
                    try session.submit(expected: token)
                    #expect(session.phase == .completed)
                    #expect(throws: RehearsalError.staleAction) { try session.submit(expected: token) }
                }
                var quick = RehearsalSession(script: try scenario.quickScript())
                try quick.select(opening.id, expected: quick.token)
                try quick.submit(expected: quick.token)
                try quick.continueAfterFeedback(expected: quick.token)
                #expect(quick.phase == .completed)
                #expect(quick.completedParts == 1)
            }
        }
    }
}

@Test func activationRehearsalUsesSelectedSituationAndCompletesInOnePart() throws {
    for path in Path.allCases {
        let fallback = try RehearsalLibrary.activationScript(path: path, preferred: nil)
        #expect(fallback.situation == RehearsalLibrary.defaultSituation(for: path))
        for situation in PracticeSituation.allCases {
            let script = try RehearsalLibrary.activationScript(path: path, preferred: situation)
            #expect(script.situation == situation)
            #expect(script.steps.count == 1)
            for choice in script.steps[0].format.choices {
                var session = RehearsalSession(script: script)
                let start = session.token
                try session.select(choice.id, expected: start)
                #expect(throws: RehearsalError.staleAction) { try session.submit(expected: start) }
                try session.submit(expected: session.token)
                #expect(session.perspective == choice.perspective)
                try session.continueAfterFeedback(expected: session.token)
                #expect(session.phase == .completed)
            }
        }
    }
}

@Test func recommendationsRespectRecentExplicitRatingAndReturnAfterGap() throws {
    var profile = try Profile(timezoneID: "Asia/Aqtobe", selectedPath: .social, preference: .standard)
    let first = try rehearsalTestChallenge(1)
    let second = try rehearsalTestChallenge(2)
    try profile.mutate(.social) {
        try $0.begin(first, variant: .standard, today: 10, entitled: false)
        _ = try $0.complete(first, today: 10, entitled: false)
        try $0.rate(challengeID: first.id, rating: .hard)
        try $0.begin(second, variant: .standard, today: 11, entitled: false)
        _ = try $0.complete(second, today: 11, entitled: false)
    }
    let before = profile
    #expect(try RehearsalLibrary.recommendation(for: profile, today: 12).reason == .gentlerPractice)
    let returning = try RehearsalLibrary.recommendation(for: profile, today: 13)
    #expect(returning.reason == .returning)
    #expect(returning.script.steps.count == 1)
    #expect(try RehearsalLibrary.recommendation(for: profile, today: Int.max).reason == .gentlerPractice)
    #expect(profile == before)
    try profile.mutate(.social) { try $0.rate(challengeID: second.id, rating: .right) }
    #expect(try RehearsalLibrary.recommendation(for: profile, today: 12).reason == .pathDefault)
}

@Test func contextualRecommendationKeepsPrivatePracticeAndRejectsForeignStep() throws {
    var profile = try Profile(timezoneID: "Asia/Aqtobe", selectedPath: .social, preference: .standard)
    profile.preferredSituation = .interview
    let first = try rehearsalTestChallenge(1)
    let foreign = try rehearsalTestChallenge(2, path: .speaking)
    let recommendation = try RehearsalLibrary.recommendation(for: profile, today: 1, step: foreign)
    #expect(recommendation.step == nil)
    #expect(recommendation.script.situation == .conversation)
    try profile.mutate(.social) {
        try $0.begin(first, variant: .alternative, today: 1, entitled: false)
        _ = try $0.complete(first, today: 1, entitled: false)
        try $0.rate(challengeID: first.id, rating: .easy)
    }
    let before = profile
    let privateAgain = try RehearsalLibrary.recommendation(for: profile, today: 2)
    #expect(privateAgain.script.steps.count == 1)
    #expect(privateAgain.reason == .gentlerPractice)
    #expect(profile == before)
}

@Test func explicitTalkAndGroupContextsWorkAcrossBothExerciseBanks() throws {
    let root = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
    let curriculum = try Curriculum.load(Data(contentsOf: root.appendingPathComponent("Content/content.json")))
    let talk = try #require(curriculum.exercise(path: .speaking, id: 130))
    let alternateTalk = try #require(curriculum.exercise(path: .speaking, id: 1130))
    let group = try #require(curriculum.exercise(path: .speaking, id: 1147))
    let question = try #require(curriculum.exercise(path: .speaking, id: 1148))
    #expect(RehearsalLibrary.situation(for: talk, preferred: .call) == .presentation)
    #expect(RehearsalLibrary.situation(for: alternateTalk, preferred: .interview) == .presentation)
    #expect(RehearsalLibrary.situation(for: group, preferred: .call) == .group)
    #expect(RehearsalLibrary.situation(for: question, preferred: .interview) == .interview)
    #expect(RehearsalLibrary.situation(for: question) == .presentation)
}

@Test func privateRevisitCooldownIsLocalAndRespectsExplicitHide() throws {
    var progress = PathProgress()
    let step = try rehearsalTestChallenge(1)
    try progress.begin(step, variant: .alternative, today: 1, entitled: false)
    try progress.complete(step, today: 1, entitled: false)
    try progress.rate(challengeID: step.id, rating: .hard)
    let before = progress
    let item = try #require(progress.hardRevisits(today: 3).first)
    var prefs = RevisitPreferences()
    let change1 = prefs.pauseAfterPractice(step: item, progress: progress, today: 0)
    #expect(!change1)
    let change2 = prefs.pauseAfterPractice(step: item, progress: PathProgress(path: .speaking), today: 3)
    #expect(!change2)
    let change3 = prefs.pauseAfterPractice(step: item, progress: progress, today: 3)
    #expect(change3)
    #expect(progress.suggestedRevisits(today: 9, preferences: prefs).isEmpty)
    let change4 = prefs.pauseAfterPractice(step: item, progress: progress, today: 9)
    #expect(!change4)
    #expect(progress.suggestedRevisits(today: 10, preferences: prefs) == [item])
    #expect(progress.hardRevisits(today: 9) == [item])
    let change5 = prefs.choose(.hide, step: item, progress: progress, today: 10)
    #expect(change5)
    let change6 = prefs.pauseAfterPractice(step: item, progress: progress, today: 20)
    #expect(!change6)
    #expect(prefs.isSuppressed(item, today: 100))
    #expect(RevisitPreferences.read(try JSONEncoder().encode(prefs)) == prefs)
    #expect(progress == before)
}

@Test func upcomingEventRecommendationUsesContextButNotAfterEventOrOnAnotherPath() throws {
    let root = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
    let curriculum = try Curriculum.load(Data(contentsOf: root.appendingPathComponent("Content/content.json")))
    var profile = try Profile(timezoneID: "Asia/Aqtobe", selectedPath: .speaking,
                              preference: .standard, preferredSituation: .presentation)
    try profile.addEvent(situation: .interview, worry: nil, eventDay: 104, today: 100, curriculum: curriculum)
    let before = profile
    let event = try RehearsalLibrary.recommendation(for: profile, today: 100)
    #expect(event.script.situation == .interview && event.reason == .upcomingEvent && event.step == nil)
    #expect(try RehearsalLibrary.recommendation(for: profile, today: 104).script.situation == .interview)
    let talk = try #require(curriculum.exercise(path: .speaking, id: 130))
    #expect(try RehearsalLibrary.recommendation(for: profile, today: 100, step: talk).script.situation == .presentation)
    #expect(try RehearsalLibrary.recommendation(for: profile, today: 105).script.situation == .presentation)
    #expect(profile == before)
    profile.selectedPath = .social
    #expect(try RehearsalLibrary.recommendation(for: profile, today: 100).script.situation == .conversation)
    profile.selectedPath = .speaking
    try profile.closeEvent(.cancelled)
    #expect(try RehearsalLibrary.recommendation(for: profile, today: 100).script.situation == .presentation)
}
