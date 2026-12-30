import Foundation

/// Original development copy; independent editorial and translation review
/// required before release. Stable script/step/choice identifiers are not text keys.
public enum RehearsalLibrary {
    public static func script(for situation: PracticeSituation) throws -> RehearsalScript {
        typealias Choice = RehearsalChoice
        func c(_ id: String, _ text: String, _ perspective: String) -> Choice {
            Choice(id: id, text: text, perspective: perspective)
        }
        let title: String, first: String, follow: String, practice: String
        let options: [Choice], followOptions: [Choice]
        switch situation {
        case .conversation:
            title = "Start a conversation"
            first = "You are waiting with someone you know who seems open to chatting. What could you say?"
            options = [
                c("greet", "Hi! How has your day been?", "A simple greeting leaves room for a reply."),
                c("context", "Have you been here before?", "A shared setting can give you something natural to talk about."),
                c("wait", "I'll wait for a better moment.", "Waiting is reasonable if the other person seems occupied or you prefer not to chat.")]
            follow = "Pip, as your practice partner: Pretty good, thanks. What about you?"
            followOptions = [
                c("detail", "Good, I went for a walk earlier.", "A small, non-sensitive detail gives the other person an opening."),
                c("brief", "Not bad, thanks.", "A brief reply is enough. You do not owe a longer conversation.")]
            practice = "Try a greeting and a possible closing in your usual communication style. Stop whenever you want."
        case .group:
            title = "Speak in a group"
            first = "A familiar group is discussing an ordinary shared plan. You have an idea. How could you enter the discussion?"
            options = [
                c("add", "I'd like to add one thought.", "This signals that you have something to contribute."),
                c("question", "Could I ask a question about that?", "A relevant question is another way to take part."),
                c("later", "I'll think about it and share later.", "Taking time is a valid option, particularly when the group allows follow-up.")]
            follow = "Pip, as a group member: What do you think we should do?"
            followOptions = [
                c("idea", "I would suggest one option, because…", "A preference and a reason can make your idea easier to understand."),
                c("clarify", "Could you clarify what we need to decide?", "Clarifying the task may be more useful than rushing to an answer.")]
            practice = "Rehearse one contribution or question. You may use notes, sign, write or speak."
        case .call:
            title = "Make a phone call"
            first = "Imagine calling an office to ask an ordinary practical question. How might you begin?"
            options = [
                c("direct", "Hello, I'm calling to ask about your hours.", "A brief purpose helps the listener understand what you need."),
                c("check", "Hello, is now a good time to ask a question?", "Checking availability can be considerate."),
                c("alternative", "I'll write down my question first.", "A written prompt or another accessible contact method may suit you.")]
            follow = "Pip, as the person answering: Could you repeat your question?"
            followOptions = [
                c("repeat", "Of course. I'd like to know your opening hours.", "Repeating the key detail may help."),
                c("pause", "One moment, I'll check my notes.", "A pause and notes are useful communication supports.")]
            practice = "Privately rehearse a greeting, a question and a thank-you. No actual call is required."
        case .presentation:
            title = "Give a presentation"
            first = "You are preparing a short explanation of a familiar topic for a willing listener. How might you open?"
            options = [
                c("point", "Today I'd like to share one idea.", "A clear opening helps the listener follow your main point."),
                c("example", "Here's a small example of what I mean.", "An accurate, relevant example can make an idea concrete."),
                c("notes", "I'll use a short outline to guide me.", "Notes are a valid support, not a sign of weakness.")]
            follow = "Pip, as your listener: What is the one thing you want me to remember?"
            followOptions = [
                c("summary", "The main point is…", "A concise summary helps distinguish the key idea from details."),
                c("time", "Give me a moment to put that into words.", "Taking time can support a clearer answer.")]
            practice = "Try a beginning, one main point and a closing. Use any communication aids you prefer."
        case .boundary:
            title = "Set a boundary"
            first = "Someone makes an optional, low-stakes request, but you already have plans. What could you say?"
            options = [
                c("accept", "I can help if I have enough time.", "Consider your capacity and any responsibilities before agreeing."),
                c("decline", "That doesn't work for me today.", "A clear limit can help the other person understand your availability."),
                c("negotiate", "Could we discuss another time?", "An alternative may help if the request is flexible and you want to offer one.")]
            follow = "Pip, as your practice partner: Could you do it another day instead?"
            followOptions = [
                c("consider", "I'll check and get back to you.", "You can ask for time instead of committing immediately."),
                c("limit", "I can't take that on right now.", "Restating a limit may be appropriate in a safe, optional exchange.")]
            practice = "Rehearse a small boundary privately. Consider context and shared obligations; disengage if a situation becomes unsafe."
        case .interview:
            title = "Prepare for an interview"
            first = "Imagine an interviewer asking about a skill you have practised. How might you begin?"
            options = [
                c("example", "One example is a project where I…", "A relevant example can support your answer."),
                c("clarify", "Could you tell me which part you'd like me to focus on?", "Clarifying a broad question may help you give a useful answer."),
                c("pause", "Let me think of a relevant example.", "A brief pause can help you choose an accurate example.")]
            follow = "Pip, as the interviewer: What did you learn from that experience?"
            followOptions = [
                c("lesson", "I learned that…", "A specific, genuine lesson can explain how you approached the experience."),
                c("uncertainty", "I'm still developing that skill.", "Acknowledging what you are learning can be appropriate; avoid making unsupported claims.")]
            practice = "Rehearse one accurate example and what you learned from it. You do not need to record or share it."
        }
        return try RehearsalScript(id: "situation." + situation.rawValue + ".v1", situation: situation, title: title, steps: [
            RehearsalStep(id: "opening", prompt: first, format: .responseSelection(options)),
            RehearsalStep(id: "reply", prompt: follow, format: .dialogue(followOptions), replies: contextualReplies(for: situation)),
            RehearsalStep(id: "private", prompt: practice, format: .guidedPractice)
        ])
    }

    private static func contextualReplies(for situation: PracticeSituation) -> [String: DialogueReply] {
        func reply(_ prompt: String, _ first: String, _ second: String) -> DialogueReply {
            DialogueReply(prompt: "Pip · scripted scenario: " + prompt, choices: [
                RehearsalChoice(id: "reply1", text: first, perspective: "Consider whether this response fits your circumstances. You can adapt it."),
                RehearsalChoice(id: "reply2", text: second, perspective: "This is another possible way to respond or pause. Choose what suits you.")
            ])
        }
        switch situation {
        case .conversation: return [
            "greet": reply("Pretty good, thanks. What about you?", "Not bad, thanks.", "I'm enjoying a quiet day."),
            "context": reply("Yes, I have been here before.", "Oh, nice. Do you come here often?", "Thanks, that's helpful."),
            "wait": reply("No need to continue the conversation right now.", "I'll give them space.", "I'll return to my own activity.")]
        case .group: return [
            "add": reply("Of course. What did you have in mind?", "One option is to start earlier.", "I'd like to explain one small idea."),
            "question": reply("Sure. What's your question?", "What time would work for everyone?", "Could you clarify the plan?"),
            "later": reply("That's fine; we can revisit this later.", "Thanks, I'll think it over.", "I'll share if I have something useful.")]
        case .call: return [
            "direct": reply("Certainly. Which day are you asking about?", "Could you tell me about Saturday?", "I'm asking about today's hours."),
            "check": reply("Yes, how can I help?", "I'd like to know your opening hours.", "I have a quick question about your schedule."),
            "alternative": reply("You have time to prepare before calling.", "I'll write down the hours question.", "I'll choose another contact method if available.")]
        case .presentation: return [
            "point": reply("What is your main idea?", "The main idea is…", "Let me refer to my notes."),
            "example": reply("What does your example illustrate?", "It illustrates the main point because…", "I'll explain the connection briefly."),
            "notes": reply("Take your time with the outline.", "I'll begin with the first point.", "I'll check my notes before continuing.")]
        case .boundary: return [
            "accept": reply("When would you know if you have time?", "I'll check before committing.", "I can't promise a time yet."),
            "decline": reply("Okay, thanks for letting me know.", "Thanks for understanding.", "I appreciate you checking with me."),
            "negotiate": reply("Could another day work?", "I'll check my schedule first.", "I may not be available another day either.")]
        case .interview: return [
            "example": reply("What was your role in that project?", "My actual role was…", "I'll describe my contribution."),
            "clarify": reply("Please focus on how you used the skill.", "I'll describe one specific example.", "I'll explain the skill and the result."),
            "pause": reply("Of course. Take a moment.", "Thank you. One example is…", "I'd like to choose an accurate example.")]
        }
    }

    public static func defaultSituation(for path: Path) -> PracticeSituation {
        switch path {
        case .social: .conversation
        case .speaking: .presentation
        case .assertiveness: .boundary
        }
    }

    /// One authored response for onboarding, independent of journey rewards.
    /// Explicit situational preference takes precedence over the selected path.
    public static func activationScript(path: Path, preferred: PracticeSituation?) throws -> RehearsalScript {
        let situation = preferred ?? defaultSituation(for: path)
        let source = try script(for: situation)
        return try RehearsalScript(id: "activation." + situation.rawValue + ".v1", situation: situation,
                                   title: source.title, steps: Array(source.steps.prefix(1)))
    }

}

public struct PracticeRecommendation: Equatable, Sendable {
    public enum Reason: Equatable, Sendable {
        case preferredSituation, upcomingEvent, preparationPlan, pathDefault, gentlerPractice, returning
    }
    /// Why this particular scenario was chosen, independently of its pace.
    public enum Focus: Equatable, Sendable {
        case stepSkill(Skill)
        case eventConcern(EventWorry)
        case practiceVariety(Skill)
    }
    public let script: RehearsalScript
    public let reason: Reason
    /// The step this rehearsal goes with, when today's step is still ahead.
    public let step: Challenge?
    public let focus: Focus?
}
/// An optional practice from the unwalked side of a finished climb.
public struct SummitPractice: Equatable, Sendable, Identifiable {
    public let exercise: Challenge
    public let script: RehearsalScript
    public var id: Int { exercise.id }
}

public extension RehearsalLibrary {
    static func compatibleSituation(_ preferred: PracticeSituation?, for path: Path) -> PracticeSituation? {
        guard let preferred else { return nil }
        switch (path, preferred) {
        case (.social, .conversation), (.social, .group), (.social, .call),
             (.speaking, .presentation), (.speaking, .group), (.speaking, .call), (.speaking, .interview),
             (.assertiveness, .boundary), (.assertiveness, .group), (.assertiveness, .call):
            return preferred
        default: return nil
        }
    }

    /// Match the exercise by stable identity, not its position. A broad exercise can
    /// use the situation chosen by the person; an explicit subject takes precedence.
    static func situation(for step: Challenge, preferred: PracticeSituation? = nil) -> PracticeSituation {
        // Event steps carry their situation, even without a suggested spoken line.
        if let situation = PracticeSituation(rawValue: step.category) { return situation }
        switch (step.path, step.id) {
        // The alternate bank contains independently authored contexts: a paired
        // exercise's position never makes it the same situation as its sibling.
        case (.social, 1022), (.social, 1034), (.social, 1042), (.social, 1048),
             (.speaking, 1107), (.speaking, 1121), (.speaking, 1144), (.speaking, 1150),
             (.assertiveness, 1229), (.assertiveness, 1249): return .call
        case (.social, 1054): return .conversation
        case (.social, 46), (.social, 1046): return .group
        case (.social, 31...32), (.social, 37), (.social, 43), (.social, 54),
             (.social, 1031...1032), (.social, 1037), (.social, 1043): return .boundary
        case (.speaking, 132), (.speaking, 140), (.speaking, 145), (.speaking, 148), (.speaking, 153),
             (.speaking, 1132), (.speaking, 1140), (.speaking, 1145), (.speaking, 1148), (.speaking, 1153):
            // Question-and-answer exercises fit an interview if the person chose one.
            // Otherwise they support speaking in front of an audience.
            return preferred == .interview ? .interview : .presentation
        case (.speaking, 137), (.speaking, 1130), (.speaking, 1137), (.speaking, 1147): return .group
        // Explicit talks and presentations are not generic phone calls or interviews.
        case (.speaking, 118), (.speaking, 130), (.speaking, 134), (.speaking, 147), (.speaking, 150...151), (.speaking, 160),
             (.speaking, 1118), (.speaking, 1134), (.speaking, 1151), (.speaking, 1160): return .presentation
        case (.assertiveness, 231...233), (.assertiveness, 236), (.assertiveness, 240), (.assertiveness, 254),
             (.assertiveness, 1231...1233), (.assertiveness, 1236), (.assertiveness, 1240): return .group
        case (.assertiveness, 211...224), (.assertiveness, 227...229), (.assertiveness, 246), (.assertiveness, 252),
             (.assertiveness, 1211...1224), (.assertiveness, 1227...1228), (.assertiveness, 1246), (.assertiveness, 1252), (.assertiveness, 1254): return .boundary
        default:
            return compatibleSituation(preferred, for: step.path) ?? defaultSituation(for: step.path)
        }
    }

    /// Today's step, when it's still ahead, picks the situation; otherwise the
    /// active upcoming event wins over an explicit compatible preference and
    /// the path default. A gentle starting preference or last hard rating suggests a shorter rehearsal,
    /// never a mandatory change to difficulty or a journey award.
    static func recommendation(for profile: Profile, today: Int? = nil, step: Challenge? = nil,
                               curriculum: Curriculum? = nil) throws -> PracticeRecommendation {
        let matchedStep = step.flatMap { $0.path == profile.selectedPath ? $0 : nil }
        let preferred = compatibleSituation(profile.preferredSituation, for: profile.selectedPath)
        let eventContext: PracticeSituation? = {
            guard let today, let event = profile.event, event.path == profile.selectedPath,
                  let phase = profile.eventPhase(today: today) else { return nil }
            switch phase {
            case .counting, .today, .unscheduled: return event.situation
            case .after: return nil
            }
        }()
        let context = eventContext ?? preferred
        let situation = matchedStep.map { self.situation(for: $0, preferred: context) } ?? context ?? defaultSituation(for: profile.selectedPath)
        let progress = profile.progress(for: profile.selectedPath)
        let general = try script(for: situation)
        let focused = focusedScenario(situation: situation, step: matchedStep, event: eventContext == situation ? profile.event : nil,
                                      profile: profile, today: today, curriculum: curriculum)
        let source = focused?.scenario.script ?? general
        let suggestion = progress.suggestion(today: today ?? Int.max, preference: profile.preference)
        // An explicit private or gentle pace, a break or recent expressed difficulty
        // can offer one shorter part. An abandoned attempt is not a difficulty rating.
        let returning = suggestion.reason == .returning || suggestion.reason == .returningPrivate
        if suggestion.variant != .standard {
            let guided = try guidedScript(source, specialized: focused != nil)
            return PracticeRecommendation(script: guided, reason: returning ? .returning : .gentlerPractice,
                                          step: matchedStep, focus: focused?.focus)
        }
        let reason: PracticeRecommendation.Reason = situation == eventContext ? .upcomingEvent
            : situation == preferred ? .preferredSituation : .pathDefault
        return PracticeRecommendation(script: source, reason: reason, step: matchedStep, focus: focused?.focus)
    }

    /// Today's off-climb preparation is independent of the selected climb. Its
    /// private rehearsal never carries a journey step target or starts a plan.
    static func recommendation(for plan: RepeatPlan, profile: Profile, today: Int,
                               curriculum: Curriculum) throws -> PracticeRecommendation? {
        guard profile.openRepeat(today: today) == plan, !plan.doneToday(today),
              let step = curriculum.nextStep(of: plan) else { return nil }
        let focused = focusedScenario(situation: plan.situation, step: step, event: nil,
                                      profile: profile, today: today, curriculum: curriculum)
        let general = try script(for: plan.situation)
        let source = focused?.scenario.script ?? general
        let pace = profile.progress(for: step.path).suggestion(today: today, preference: profile.preference)
        let rehearsal: RehearsalScript
        if pace.variant == .standard { rehearsal = source }
        else { rehearsal = try guidedScript(source, specialized: focused != nil) }
        return PracticeRecommendation(script: rehearsal, reason: .preparationPlan, step: nil, focus: focused?.focus)
    }

    private static func guidedScript(_ source: RehearsalScript, specialized: Bool) throws -> RehearsalScript {
        let id = specialized ? source.id + ".guided" : "short." + source.situation.rawValue + ".v1"
        return try RehearsalScript(id: id, situation: source.situation, title: source.title,
                                   steps: Array(source.steps.suffix(1)))
    }

    /// Specialize only within the established situation. A step's authored skill,
    /// then an explicit event concern, beats variety. An unrelated script never
    /// replaces a matched challenge's context.
    private static func focusedScenario(situation: PracticeSituation, step: Challenge?, event: EventPlan?,
                                        profile: Profile, today: Int?, curriculum: Curriculum?)
        -> (scenario: PrepareScenario, focus: PracticeRecommendation.Focus)? {
        if step != nil && step?.skill == nil { return nil }
        guard let tagged = try? PrepareLibrary.additional(for: situation) else { return nil }
        if let step {
            guard let skill = step.skill else { return nil }
            // These two authored exercises specifically practise reclaiming a
            // turn, rather than just entering a discussion.
            if situation == .group, [137, 236].contains(step.id),
               let match = tagged.first(where: { $0.id == "prepare.group.interrupted.v1" }) {
                return (match, .stepSkill(skill))
            }
            guard let match = tagged.first(where: { $0.skills.contains(skill) }) else { return nil }
            return (match, .stepSkill(skill))
        }
        // Only directly authored matches; neither a mood nor an unanswered prompt
        // is a worry, and no general event script claims to address a concern.
        if let worry = event?.worry {
            let id: String?
            switch (situation, worry) {
            case (.presentation, .questions): id = "prepare.presentation.questions.v1"
            case (.presentation, .forgetting): id = "prepare.presentation.lost-place.v1"
            case (.interview, .questions): id = "prepare.interview.clarify-question.v1"
            default: id = nil
            }
            if let id, let match = tagged.first(where: { $0.id == id }) { return (match, .eventConcern(worry)) }
        }
        // No step ready: use actual earned skill practice and the person's situation.
        // Only rank after some history exists. This is variety, not a deficit score.
        guard let today, (-3_000_000...3_000_000).contains(today), let curriculum,
              !tagged.isEmpty else { return nil }
        let history = curriculum.skillsPractised(profile, today: today)
        guard !history.isEmpty else { return nil }
        let recent = curriculum.skillsPractised(profile, today: today, days: 30)
        let bySkill = Dictionary(uniqueKeysWithValues: recent.map { ($0.skill, $0) })
        let offset = (today % tagged.count + tagged.count) % tagged.count
        let rotated = Array(tagged.dropFirst(offset)) + Array(tagged.prefix(offset))
        let ranked = rotated.enumerated().compactMap { index, scenario -> (Int, PrepareScenario, Skill, Int, Int)? in
            guard let skill = scenario.skills.first else { return nil }
            let practice = bySkill[skill]
            return (index, scenario, skill, practice?.count ?? 0, practice?.lastDay ?? Int.min)
        }.sorted { ($0.3, $0.4, $0.0) < ($1.3, $1.4, $1.0) }
        guard let best = ranked.first else { return nil }
        return (best.1, .practiceVariety(best.2))
    }

    /// A civil-day rotation of the unused exercises on the finished path.
    /// It is discovery, not a schedule of obligations: no completion log or
    /// inference about missed practices. Real preparation takes precedence.
    static func summitPractice(for profile: Profile, today: Int, curriculum: Curriculum) -> SummitPractice? {
        let path = profile.selectedPath
        let progress = profile.progress(for: path)
        guard (-3_000_000...3_000_000).contains(today), progress.reachedSummit,
              let last = progress.completions.last, last.dayOrdinal <= today,
              !profile.hasPendingRepeat(today: today) else { return nil }
        if profile.event?.path == path, let phase = profile.eventPhase(today: today) {
            switch phase {
            case .counting, .today, .unscheduled: return nil
            case .after: break
            }
        }
        // Stable catalog order and seed make the choice repeatable for a home
        // day and cover the bank over successive days without storing anything.
        let bank = curriculum.unusedExercises(profile: profile, path: path)
            .filter { $0.supports(.alternative) }
            .sorted { ($0.day, $0.id) < ($1.day, $1.id) }
        guard !bank.isEmpty else { return nil }
        let offset = Int((profile.exerciseSeed ?? 0) % UInt64(bank.count))
        let index = ((today % bank.count + bank.count) % bank.count + offset) % bank.count
        // If a draft exercise fails script validation, continue to a usable one.
        for shift in 0..<bank.count {
            let exercise = bank[(index + shift) % bank.count]
            if let script = try? extraScript(for: exercise, profile: profile) {
                return SummitPractice(exercise: exercise, script: script)
            }
        }
        return nil
    }

    /// The same bank for explicit discovery. Count only usable private scripts,
    /// even if an older catalog includes an exercise without a valid alternative.
    static func summitLibrary(path: Path, profile: Profile, curriculum: Curriculum) -> [SummitPractice] {
        guard profile.progress(for: path).reachedSummit else { return [] }
        return curriculum.unusedExercises(profile: profile, path: path).compactMap { exercise in
            guard let script = try? extraScript(for: exercise, profile: profile) else { return nil }
            return SummitPractice(exercise: exercise, script: script)
        }
    }

    /// After the summit, unassigned bank exercises can be practised privately.
    /// Never creates a journey attempt or awards another completion.
    static func extraPractice(challengeID: Int, path: Path, profile: Profile, curriculum: Curriculum) throws -> RehearsalScript {
        guard profile.progress(for: path).reachedSummit,
              let exercise = curriculum.unusedExercises(profile: profile, path: path).first(where: { $0.id == challengeID })
        else { throw JourneyError.unavailable }
        return try extraScript(for: exercise, profile: profile)
    }

    private static func extraScript(for exercise: Challenge, profile: Profile) throws -> RehearsalScript {
        guard let prompt = exercise.text(for: .alternative) else { throw JourneyError.unavailable }
        return try RehearsalScript(id: "extra." + exercise.path.rawValue + "." + String(exercise.id),
            situation: situation(for: exercise, preferred: compatibleSituation(profile.preferredSituation, for: exercise.path)),
            title: exercise.title,
            steps: [RehearsalStep(id: "private", prompt: prompt, format: .guidedPractice)])
    }

    /// Only a completed canonical step can be revisited. No entitlement
    /// lookup is needed to read earned history; this private exercise cannot
    /// call a progression mutation or award another completion.
    static func revisit(challengeID: Int, path: Path, profile: Profile, curriculum: Curriculum) throws -> RehearsalScript {
        let progress = profile.progress(for: path)
        guard let index = progress.completions.firstIndex(where: { $0.challengeID == challengeID }),
              let challenge = curriculum.resolved(profile: profile, path: path, day: index + 1),
              challenge.id == challengeID,
              let alternative = challenge.text(for: .alternative)
        else { throw JourneyError.unavailable }
        return try RehearsalScript(id: "revisit." + path.rawValue + "." + String(challengeID),
            situation: situation(for: challenge, preferred: compatibleSituation(profile.preferredSituation, for: path)), title: challenge.title, steps: [
                RehearsalStep(id: "private", prompt: alternative, format: .guidedPractice)
            ])
    }
}


// MARK: - Prepare Now

/// A curated situation and its immediate, private preparation cue.
/// The same validated rehearsal state machine powers both practice lengths.
public struct PrepareScenario: Identifiable, Equatable, Sendable {
    public let script: RehearsalScript
    public let cue: String
    /// Authored, stable scenario skills. First is primary; the others are direct
    /// matches for a step. General situation scripts deliberately have none.
    public let skills: [Skill]

    init(script: RehearsalScript, cue: String, skills: [Skill] = []) {
        self.script = script
        self.cue = cue
        self.skills = skills
    }

    public var id: String { script.id }
    public var title: String { script.title }
    public var situation: PracticeSituation { script.situation }

    public func quickScript() throws -> RehearsalScript {
        try RehearsalScript(id: script.id + ".quick.v1", situation: situation, title: title,
                            steps: Array(script.steps.prefix(1)))
    }
}

/// Original, offline content; no third-party runtime or copied source.
/// Inspired by Narratore's separation of story authoring from execution and
/// SwiftInk's branching narrative model. Editorial and localization review pending.
public enum PrepareLibrary {
    public static func scenarios(for situation: PracticeSituation) throws -> [PrepareScenario] {
        let cue: String
        switch situation {
        case .conversation: cue = "Start with a greeting or a shared topic. A short exchange is enough."
        case .group: cue = "Choose one useful point or question. You can also contribute later."
        case .call: cue = "Write down your purpose and one question before calling."
        case .presentation: cue = "Prepare an opening, one main point and a closing."
        case .boundary: cue = "Choose a clear, respectful limit. Offer an alternative only if it suits you."
        case .interview: cue = "Prepare a genuine example, what you did and what you learned."
        }
        return [PrepareScenario(script: try RehearsalLibrary.script(for: situation), cue: cue)]
            + (try additional(for: situation))
    }

    // Each opening has its own authored follow-up and two possible replies, each with a specific explanation.
    private typealias Branch = (line: String, feedback: String, prompt: String, reply1: String, reply2: String, why1: String, why2: String)

    private static func make(situation: PracticeSituation, id: String, title: String, skills: [Skill], cue: String,
                             prompt: String, first: Branch, second: Branch, practice: String) throws -> PrepareScenario {
        func reply(_ branch: Branch) -> DialogueReply {
            DialogueReply(prompt: branch.prompt, choices: [
                RehearsalChoice(id: "reply1", text: branch.reply1,
                                perspective: branch.why1),
                RehearsalChoice(id: "reply2", text: branch.reply2,
                                perspective: branch.why2)
            ])
        }
        let opening = RehearsalStep(id: "opening", prompt: prompt, format: .responseSelection([
            RehearsalChoice(id: "first", text: first.line, perspective: first.feedback),
            RehearsalChoice(id: "second", text: second.line, perspective: second.feedback)
        ]))
        let fallback = reply(first)
        let follow = RehearsalStep(id: "follow", prompt: fallback.prompt, format: .dialogue(fallback.choices),
                                   replies: ["first": fallback, "second": reply(second)])
        let script = try RehearsalScript(id: "prepare." + id + ".v1", situation: situation, title: title,
                                        steps: [opening, follow, RehearsalStep(id: "private", prompt: practice, format: .guidedPractice)])
        return PrepareScenario(script: script, cue: cue, skills: skills)
    }

    fileprivate static func additional(for situation: PracticeSituation) throws -> [PrepareScenario] {
        switch situation {
        case .conversation:
            return [
                try make(situation: situation, id: "conversation.first-meeting", title: "Meet someone new", skills: [.starting],
                         cue: "Start with a shared setting. Ask one question, and leave room for a short answer.", prompt: "At a university or community event, someone nearby seems open to chatting. How could you start?",
                         first: ("Hello, is this your first time here?", "A shared experience makes the question easy to answer.", "Yes, it is. I don't know many people yet.", "Same here. What brought you to the event?", "I hope you enjoy it. I'll let you settle in.",
                                 "Following up on why they came gives them a topic they can choose to share.", "A friendly exit lets both of you settle in without having to keep talking."),
                         second: ("Hi, I'm new here. Mind if I introduce myself?", "A brief introduction offers a choice to engage.", "Sure, nice to meet you. I'm just about to find my seat.", "Nice to meet you too. See you around.", "Of course, I'll catch you another time.",
                                 "A short goodbye respects their need to find a seat and leaves the door open.", "Accepting their timing shows you heard them; you don't need to arrange another meeting."),
                         practice: "Try an introduction and a polite exit. You can write or say both privately."),
                try make(situation: situation, id: "conversation.reconnect", title: "Reconnect with someone", skills: [.reaching],
                         cue: "A simple greeting is enough. Offer a specific invitation without assuming availability.", prompt: "You want to reconnect with an acquaintance you have not spoken to for a while. What could you say?",
                         first: ("Hi, it's been a while. How have you been?", "This leaves the other person room to respond without pressure.", "Good to hear from you! I've been busy lately.", "No worries. Hope things are going well.", "Would you like to catch up another time?",
                                 "Acknowledging their busy period without asking for details gives them room.", "An invitation can open a possibility without demanding a date right now."),
                         second: ("Would you like to grab a coffee sometime? No pressure.", "A clear invitation lets them decide whether it works.", "Thanks for asking. I can't this week.", "Of course. Let me know if another time suits you.", "No problem. Take care!",
                                 "Leaving the timing with them respects the declined invitation without guessing why.", "A warm close accepts their answer and removes any obligation to reschedule."),
                         practice: "Rehearse a greeting and a response to a declined invitation. You do not need to send a message."),
                try make(situation: situation, id: "conversation.keep-going", title: "Keep a chat going", skills: [.keeping, .listening],
                         cue: "Pick up one word they said and ask about it. A short pause is fine.", prompt: "You're chatting with a neighbour, and they say they spent the weekend in the garden. What could you say next?",
                         first: ("The garden? What are you growing?", "Asking about their own word shows you were listening.", "Mostly tomatoes. They're not doing very well this year.", "That's a pity. What do you think went wrong?", "I've never grown anything. Is it hard to start?",
                                 "You acknowledge their disappointment before asking about a topic they introduced.", "A beginner's question invites them to share knowledge without needing you to know gardening."),
                         second: ("That sounds nice. I mostly stayed in and read.", "Sharing something small gives them something to ask about too.", "Oh, what were you reading?", "A detective story. I'm halfway through.", "Nothing special, but I enjoyed it. Do you read much?",
                                 "A concrete detail gives them something to respond to without a long explanation.", "A short answer followed by an invitation balances sharing and listening."),
                         practice: "Take one word from a recent chat and practise a question about it. You don't need to use it."),
                try make(situation: situation, id: "conversation.leave-chat", title: "End a chat kindly", skills: [.ending],
                         cue: "You can finish a conversation without an elaborate excuse. Choose a short closing that is true.", prompt: "You're chatting with someone at a community event and want to take a break. How might you close the conversation?",
                         first: ("It was nice chatting. I'm going to take a little break.", "A warm closing and a clear next action can be enough.", "Oh, okay. Will I see you later?", "Maybe, I'll see how the evening goes.", "I think I'll head off after my break. Enjoy the event.",
                                 "Leaving the timing open avoids making a promise you may not keep.", "A plain goodbye is appropriate when you're not planning to return."),
                         second: ("I'm going to get some water. Thanks for the conversation.", "Naming a simple next action gives the conversation a natural ending.", "I'll come with you!", "Thanks, I'd like a few minutes on my own.", "Sure, if you don't mind a quiet walk.",
                                 "Stating that you'd like some time alone clarifies a personal preference without blaming them.", "Accept company only if you genuinely want it; it's also fine to change your mind."),
                         practice: "Practise a closing and a reply if someone wants to keep talking. Choose only words that fit you."),
                try make(situation: situation, id: "conversation.quiet-moment", title: "Handle a quiet moment", skills: [.recovering, .time],
                         cue: "Pauses are part of conversation. You can ask about something shared, or simply let the pause happen.", prompt: "A friendly chat during a break goes quiet. Nobody seems to have another topic. What could you do?",
                         first: ("Have you been to this event before?", "A shared setting offers a topic that doesn't require personal information.", "A couple of times. It's quite different this year.", "What has changed since last time?", "I'm seeing it for the first time, so I'm still looking around.",
                                 "Following their observation gives the conversation a direction without inventing a new topic.", "Sharing your own situation offers context without requiring another question."),
                         second: ("I might just enjoy the quiet for a minute.", "You don't have to fill every pause, and a simple statement can make your preference clear.", "That sounds good. It's been a busy day.", "Yeah, a little quiet is nice.", "I'll be over here if you feel like chatting later.",
                                 "A brief acknowledgment is a complete response; it doesn't have to lead into another topic.", "Leaving the invitation open lets both of you decide whether to resume later."),
                         practice: "Practise one low-pressure question and one way to leave a pause alone. You can just think through them.")
            ]
        case .group:
            return [
                try make(situation: situation, id: "group.meeting", title: "Contribute in a meeting", skills: [.point, .joining],
                         cue: "Use a short entry phrase, one point, and a reason. Ask for a later turn if needed.", prompt: "In an ordinary team meeting, you have a suggestion about the shared agenda. What could you say?",
                         first: ("Could I add one suggestion before we move on?", "A clear request helps the group notice that you want a turn.", "Sure, what do you suggest?", "I'd move this item earlier because we need a decision.", "Could we check the deadline before deciding?",
                                 "Naming both the change and the reason makes the suggestion easier to consider.", "Checking a deadline first may help the group avoid deciding with incomplete information."),
                         second: ("Could I share a thought after this point?", "Asking for a turn can work when someone else is speaking.", "Yes, let's come back to you after this.", "Thanks. I'll make a quick note.", "Thanks, I can also send a short follow-up if useful.",
                                 "Making a note helps you hold onto the idea without interrupting the current speaker.", "Offering a written follow-up gives the group another way to hear your point without requiring a turn now."),
                         practice: "Privately practise a one-sentence suggestion and its reason. Notes are welcome."),
                try make(situation: situation, id: "group.disagreement", title: "Disagree in a group", skills: [.disagreeing],
                         cue: "Acknowledge the idea, explain your concern, then offer an alternative if you have one.", prompt: "A group is choosing an optional plan. You see a practical drawback. How might you contribute?",
                         first: ("I see the benefit. I'm concerned about the timing.", "Separating the idea from the person can keep the discussion focused.", "What timing would work better?", "Could we try a later start?", "Could we check everyone's availability first?",
                                 "A concrete alternative turns a timing concern into something the group can compare.", "Checking availability avoids assuming that a later time will work for everyone."),
                         second: ("I have a different view. Can we consider another option?", "An invitation to compare options leaves space for discussion.", "We don't have much time to decide.", "Could we agree on the most important constraint first?", "I can share my concern briefly and leave the decision to the group.",
                                 "Agreeing on the constraint can focus a rushed decision before comparing options.", "A concise concern lets the group know your view even if there isn't time for a full debate."),
                         practice: "Try stating a concern without assigning blame. If the situation is unsafe, you can disengage."),
                try make(situation: situation, id: "group.missed-it", title: "Say you missed something", skills: [.clearing, .listening],
                         cue: "Name the last part you followed, then ask for the next one. A specific question can make it easier to ask for clarification.", prompt: "In a group discussion, everyone moves on and you didn't follow the last point. What could you say?",
                         first: ("Sorry, I lost you after the first part. Could you go back a step?", "Saying where you got lost makes it quick to help.", "Sure. We're choosing between two dates.", "Thanks. Which one suits most people?", "Got it. The second one works for me.",
                                 "A question about the two dates moves the conversation from clarification to the actual decision.", "Naming your preference shows what you understood without needing to repeat the whole discussion."),
                         second: ("Can I check what we just agreed?", "A quick summary often helps other people as well.", "We said we'd decide by Thursday.", "Great, I'll have an answer by then.", "Thanks. Who should I send it to?",
                                 "Confirming the deadline helps you check the next action before making a commitment.", "Asking who should receive the answer resolves a practical detail that might otherwise be missed."),
                         practice: "Practise naming the last thing you understood, then asking for the next part."),
                try make(situation: situation, id: "group.interrupted", title: "Get your turn back", skills: [.joining, .limits],
                         cue: "In a safe conversation, ask for a little more time or offer to return to your point later.", prompt: "During a small team discussion, someone starts speaking before you finish your example. How could you respond?",
                         first: ("Could I finish this thought first? I'll be brief.", "This directs attention to the turn rather than assigning a motive.", "Sorry, go ahead.", "Thanks. The part I wanted to add is…", "Thanks. I just need one more sentence.",
                                 "Returning directly to the point avoids turning a small interruption into a separate debate.", "Naming the short remaining part helps set a realistic expectation for your turn."),
                         second: ("Can we come back to my example after this?", "Asking for a later turn can fit a fast-moving discussion.", "We're short on time; can you share the main point?", "Yes. The main point is…", "I can send a short note after the meeting if that's useful.",
                                 "Choosing the central point makes the response fit the available time.", "A written alternative preserves a way to contribute without competing for time now."),
                         practice: "Privately rehearse a short re-entry phrase. You can leave the discussion or seek support if speaking up would feel unsafe."),
                try make(situation: situation, id: "group.ask-help", title: "Ask for help in a group", skills: [.asking, .requesting],
                         cue: "Be specific about what you've tried and where a little help would be useful. You don't need to apologize for asking.", prompt: "In a low-stakes study or project group, you're unsure how to do the next part. What could you say?",
                         first: ("I've tried the first example, but I'm unsure about the next step. Could someone show me?", "Naming the place you're stuck gives someone a specific way to help.", "Sure, which part isn't clear?", "How do we decide which option to use?", "Could we walk through one example together?",
                                 "A focused question narrows the explanation to the part you need.", "Working through one example gives you something concrete to compare with your own work."),
                         second: ("Could we check this part together before I continue?", "A request to check together lets you ask for help without pretending you know the answer.", "I need to finish my section first.", "No problem. Is there another time we could check it?", "Thanks. I'll try the instructions again for now.",
                                 "Asking for a later time respects their availability while keeping the request open.", "Choosing another way forward lets you continue without expecting immediate help."),
                         practice: "Privately prepare one question about a made-up task. If no one is available, consider written instructions or a later check-in.")
            ]
        case .call:
            return [
                try make(situation: situation, id: "call.appointment", title: "Ask for an appointment", skills: [.requesting, .opening],
                         cue: "Write down the purpose, two possible times and any question you need answered.", prompt: "You want to book a routine appointment with an office. How might you open the call?",
                         first: ("Hello, I'd like to ask about appointment availability.", "A specific purpose helps the other person direct the call.", "We have a slot on Tuesday morning.", "Could you tell me the exact time?", "Is there a later option available?",
                                 "Confirming the exact time reduces the chance of mixing up a morning appointment.", "Asking for another slot lets you check your availability before agreeing."),
                         second: ("Hello, could you tell me how to book an appointment?", "Asking about the process is useful when you do not know it.", "You can book online or speak to reception.", "Thanks. Could you explain the online option?", "I'd prefer reception if possible.",
                                 "Asking how the online process works gives you information before choosing a method.", "Stating a contact preference helps the office know which option you can use."),
                         practice: "Practise a greeting, a time preference and a thank-you. No call is required."),
                try make(situation: situation, id: "call.clarification", title: "Ask for clarification on a call", skills: [.clearing, .listening],
                         cue: "Have your reference or notes ready. Ask for one detail at a time and repeat important information.", prompt: "During a routine call, you missed part of an explanation. What could you say?",
                         first: ("Could you repeat the last part, please?", "A specific request makes it easier to repeat the relevant detail.", "Certainly. The form is due on Friday.", "Thanks, so Friday is the deadline?", "Where can I find the form?",
                                 "Repeating the date back gives the other person a chance to correct it.", "Once the deadline is clear, asking where to find the form checks the next practical step."),
                         second: ("Could I check that I've understood correctly?", "Summarizing can help reveal misunderstandings.", "Of course, what did you understand?", "I understood that I need to send the form first.", "I'm not sure about the next step. Could you explain it again?",
                                 "Saying what you understood lets the caller fill in a specific gap.", "Naming the uncertain next step avoids pretending that you understood all of the instructions."),
                         practice: "Privately rehearse a clarification and a short summary. Use written notes or an accessible contact method."),
                try make(situation: situation, id: "call.message", title: "Leave a short message", skills: [.clearly, .sharing],
                         cue: "Your name, one reason for calling, and how to reach you. Writing it down first is fine.", prompt: "You call an office and reach their voicemail. How could your message start?",
                         first: ("Hello, my name is Sam. I'm calling about my appointment.", "Your name and reason first help them call back prepared.", "(Beep. They call back later.) Hello Sam, how can we help?", "I'd like to move it to another day, please.", "Thanks for calling back. Is there a later time free?",
                                 "Stating the change you need promptly gives the office a concrete request.", "A question about timing invites the office to explain available options before you commit."),
                         second: ("Hello, could you call me back when you have a moment? It isn't urgent.", "Saying how urgent it is lets them plan.", "(They call back later.) Hello, you left us a message.", "Yes, thank you. I have one short question.", "Thanks. Is now a good time for you?",
                                 "Thanking them and naming a short purpose helps start the return call clearly.", "Checking whether now suits them allows the conversation to happen at a workable time."),
                         practice: "Privately practise a message of two or three sentences. Use a made-up name and number if you like."),
                try make(situation: situation, id: "call.call-back", title: "Ask to call back", skills: [.time, .ending],
                         cue: "You can end a routine call and agree a better time when you need notes, privacy or a quieter place.", prompt: "An office calls about a routine question while you're in a noisy place. How might you respond?",
                         first: ("Thanks for calling. It's loud here; could we speak later?", "Explaining the practical obstacle is enough. You need not share your location.", "Of course. Would this afternoon work?", "Yes, could we agree on a time?", "Tomorrow would suit me better. Is that possible?",
                                 "Agreeing on a particular time reduces ambiguity if you can actually make it.", "Suggesting a different day is clearer than agreeing to a time that may not work."),
                         second: ("Could I take your contact details and call back through the office number?", "For an unexpected call, a contact route you can check gives you more control.", "You can call our reception desk and ask for this department.", "Thanks. I'll find the reception number myself.", "Could you tell me the department name so I know who to ask for?",
                                 "Using a number you verify independently avoids relying on details from an unexpected caller.", "A department name can help route the call without disclosing personal information."),
                         practice: "Practise a callback request using fictional contact details. No real call is needed; don't share private information."),
                try make(situation: situation, id: "call.written-details", title: "Ask for written details", skills: [.asking, .limits],
                         cue: "If written information is easier to use, ask whether a summary or accessible contact method is available.", prompt: "During a routine call about a community course, you want a written list of the dates. What could you say?",
                         first: ("Could you send the dates in writing, please?", "A specific request identifies what you need rather than asking the caller to repeat everything.", "We have a timetable on our website.", "Thanks. Which page should I look at?", "Could you tell me the name of the timetable so I can find it?",
                                 "Asking for the specific page helps you locate the information later.", "Getting the document's name gives you a way to find it if you cannot navigate to it immediately."),
                         second: ("Is there an email address or another way to ask about this instead?", "You can request an alternative contact method without explaining a personal need.", "We usually handle these questions by phone.", "Could you repeat the dates slowly so I can note them?", "Is there a public information desk I could contact?",
                                 "Taking notes at a workable pace is an option if another channel isn't available.", "Asking about another public contact avoids assuming this particular caller can offer every accommodation."),
                         practice: "Rehearse asking for an accessible format or a slower explanation. Use a fictional timetable or make a short note.")
            ]
        case .presentation:
            return [
                try make(situation: situation, id: "presentation.opening", title: "Open a presentation", skills: [.opening, .presenting],
                         cue: "Tell listeners the topic and why it matters in one or two sentences.", prompt: "You are preparing a short presentation on a topic you know. How could you start?",
                         first: ("Today I'll explain one thing that can help us understand this topic.", "A clear promise gives the audience a reason to listen.", "What will we take away from it?", "You'll have one practical example to use.", "I'll explain the main idea and show a short example.",
                                 "A practical takeaway tells listeners what they can do with the information.", "An idea followed by an example sets a simple structure for the rest of the talk."),
                         second: ("I'd like to start with a simple example.", "A relevant example can make an abstract topic concrete.", "How does that example relate to the topic?", "It shows the main issue in a small setting.", "I'll explain the connection before moving on.",
                                 "Explaining the example's purpose connects it to the topic rather than leaving listeners to infer the link.", "A brief signpost tells the audience that you'll make the connection before introducing something new."),
                         practice: "Try your opening and one transition privately, using notes if helpful."),
                try make(situation: situation, id: "presentation.questions", title: "Handle a question after speaking", skills: [.answering, .unscripted],
                         cue: "Listen to the whole question. Pause, answer what you know, and acknowledge uncertainty.", prompt: "After a practice presentation, a listener asks a question you did not anticipate. How might you respond?",
                         first: ("That's a useful question. Let me think for a moment.", "A pause gives you time to formulate an accurate answer.", "Sure. I'm interested in the practical example.", "I can explain the example I used.", "I may need to check the details before answering fully.",
                                 "Returning to the example is useful when you know the relevant details.", "Naming what you still need to check keeps your answer accurate without having to improvise facts."),
                         second: ("I don't know that detail yet, but I can explain what I do know.", "Being clear about limits avoids making up an answer.", "Could you tell me which part you are confident about?", "I can explain the part I researched.", "I can share the source I used if that helps.",
                                 "Offering the part you researched separates what you know from what you don't.", "Offering the source gives the listener a way to check it; only share material you are permitted to share."),
                         practice: "Practise one answer you know and one response for a question you cannot answer."),
                try make(situation: situation, id: "presentation.lost-place", title: "Find your way back", skills: [.recovering],
                         cue: "Stop, look at your notes, and say the last thing you remember. You can take a pause without explaining why.", prompt: "Halfway through a practice talk, your next point disappears. What could you say?",
                         first: ("Let me check my notes for a second.", "Naming the pause gives you time to check your place without pretending you remember it.", "Take your time.", "Thanks. I was talking about the second example.", "Here it is. The next part is shorter.",
                                 "Repeating a remembered point gives you a natural place to resume without reconstructing every sentence.", "Finding the next point in your notes is enough; you don't need to explain the pause."),
                         second: ("So, the main point so far is this one.", "Repeating your main point gives you time, and helps people remember it.", "Could you say how it connects to the next part?", "Yes. It explains why we changed the plan.", "I'll come to that in a moment.",
                                 "A concrete link helps listeners follow the transition while you regain your place.", "Giving a clear signpost lets you postpone the detail until you're ready."),
                         practice: "Say one point out loud, stop on purpose, then find your way back with your notes."),
                try make(situation: situation, id: "presentation.shorter-talk", title: "Adapt to less speaking time", skills: [.time, .point],
                         cue: "Pick the main point and one useful example. You do not need to squeeze every planned slide into a shorter slot.", prompt: "Before a practice presentation, the organizer says your speaking time has been reduced. How could you respond?",
                         first: ("Thanks for letting me know. I'll focus on the main conclusion.", "Choosing what to keep helps you adapt without rushing through the entire presentation.", "Can you also fit in the background?", "I can give a sentence of context, then the conclusion.", "I'd rather use the time for one example and make the background available separately.",
                                 "A short context sentence can orient listeners while protecting the main point.", "Offering background separately works if you have material you're allowed to share; the talk can stay focused."),
                         second: ("Which part would be most useful for this audience?", "Checking the organizer's priorities helps you decide what to shorten.", "The audience would probably benefit most from the practical example.", "Great. I'll build the shorter talk around that example.", "I'll give the main point first and use that example if time allows.",
                                 "Building around the requested example gives the revised talk a clear focus.", "Putting your main point first gives listeners the essential information even if time runs out."),
                         practice: "Practise a short version of a fictional talk using one point and one example. Stop when you're satisfied."),
                try make(situation: situation, id: "presentation.tech-problem", title: "Present without the slides", skills: [.preparing, .explaining],
                         cue: "If a slide is unavailable, choose whether to use notes, describe a small example or ask for time. You need not make up missing facts.", prompt: "The screen stops showing your slides during a practice talk. The organizer says it may take a moment to fix. What could you say?",
                         first: ("I'll explain the main idea while we wait for the slides.", "Continuing from a point you know can keep the talk useful without pretending the slides are working.", "Could you describe the chart that was on screen?", "I can explain the main trend, but I don't remember every number.", "I'd rather wait for the chart before giving its exact figures.",
                                 "Separating the main trend from exact figures avoids presenting uncertain numbers as facts.", "Waiting for the source is reasonable when accuracy depends on seeing it."),
                         second: ("Could we pause briefly while the screen is checked?", "A pause is an option when the materials are important to what you're explaining.", "It may take a few minutes. Are there any sections you can do without it?", "Yes, I can start with the introduction from my notes.", "Not this part. Could we move it to a later slot if needed?",
                                 "An introduction you know offers a practical alternative while the equipment is checked.", "Naming the limitation and asking about another slot keeps the decision grounded in what you can actually present."),
                         practice: "Privately rehearse one sentence to use during a technical problem. You can use notes or a short pause.")
            ]
        case .boundary:
            return [
                try make(situation: situation, id: "boundary.extra-request", title: "Decline an extra request", skills: [.declining, .limits],
                         cue: "State your capacity clearly. Offer an alternative only if you actually want to.", prompt: "Someone makes a low-stakes optional request, but you do not have time. How could you respond?",
                         first: ("Thanks for asking, but I'm not available today.", "A clear limit gives the other person useful information.", "Could you make an exception just this once?", "I'm afraid I still can't today.", "I can revisit it another day if that helps.",
                                 "Restating the same limit is a way to answer pressure without adding reasons you don't owe.", "A future option is useful only if you genuinely want to offer one; otherwise you can keep your original limit."),
                         second: ("I can't take that on without changing my other plans.", "Explaining capacity may be useful when responsibilities overlap.", "Is there a smaller part you could do?", "I can check my commitments before agreeing.", "I can't help with this one.",
                                 "Checking existing commitments gives you time to decide without promising a smaller task.", "A clear decline avoids accepting a part of the request merely because it is smaller."),
                         practice: "Try a short limit and a response to a follow-up request. Consider obligations and safety."),
                try make(situation: situation, id: "boundary.feedback", title: "Raise a difficult issue", skills: [.feedback, .disagreeing],
                         cue: "Describe the specific behavior, its effect and a reasonable request. Choose a safe setting.", prompt: "In a low-stakes shared project, a repeated interruption makes it difficult to finish explaining your idea. How might you raise it?",
                         first: ("Could I finish my point before we discuss it?", "A specific request focuses on what would help right now.", "Oh, sorry. Go ahead.", "Thanks. I'll keep it brief.", "Thanks, I'd like to finish this example.",
                                 "A brief return to your point lets you use the turn that was offered.", "Naming what you want to finish keeps the request concrete instead of discussing motives."),
                         second: ("I've noticed I sometimes lose my turn. Could we take turns?", "Describing the pattern and a request can support a practical discussion.", "I didn't realize that was happening.", "Thanks for listening. Taking turns would help.", "Could we try leaving a pause before the next person speaks?",
                                 "Acknowledging their listening can lead into a specific change you want to try.", "A pause between turns is a practical proposal both people can discuss."),
                         practice: "Rehearse a specific request privately. If raising the issue could be unsafe, seek support or choose another option."),
                try make(situation: situation, id: "boundary.middle-way", title: "Look for a middle way", skills: [.middle, .wanting],
                         cue: "Say what matters to you, ask what matters to them, then offer one option you can live with.", prompt: "You and a flatmate want the living room on the same evening. How could you begin?",
                         first: ("I'd like it for a call at seven. What do you need it for?", "Saying your need and asking about theirs gives you both something to work with.", "I have a friend coming over at eight.", "I can be done by eight. Would that work?", "Could you start in the kitchen until I finish?",
                                 "A proposed end time gives you both something specific to assess.", "Suggesting a temporary alternative may help if the other space works for both of you."),
                         second: ("Could we split the evening?", "A clear first offer is easy to accept or change.", "Maybe. I need it for about two hours.", "I could take the first hour and then move.", "Two hours is long for me. Could we swap days?",
                                 "Offering an hour makes your flexibility concrete; check that the length really works for you.", "A different day is a possible option without pretending the requested two hours fits your needs."),
                         practice: "Write down one thing you need and one thing you could change. Keep any limit that matters to you."),
                try make(situation: situation, id: "boundary.time-to-decide", title: "Ask for time to decide", skills: [.time, .choosing],
                         cue: "A request doesn't always need an immediate answer. State when you can respond, if a later answer is possible.", prompt: "A friend asks you to join a weekend activity, but you don't yet know your availability. How might you respond?",
                         first: ("I'd like to check my plans before I say yes. Can I let you know tomorrow?", "A specific time gives them a way to plan without requiring you to commit now.", "We're booking tonight, so we need to know sooner.", "In that case, please don't count me in yet.", "I'll check before tonight, but don't wait for me if you need to book.",
                                 "A clear noncommitment lets them act without assuming you've agreed.", "Offering to check sooner is optional; leaving them free to book protects both people's plans."),
                         second: ("I'm not ready to decide just now.", "A plain statement can create space without explaining every reason.", "Can't you tell me now? It's only a small thing.", "I know it's a small thing, but I still need time.", "If you need an answer now, I'll sit this one out.",
                                 "Restating your need for time keeps your answer clear without arguing about the size of the request.", "Declining when no decision time is available can be an honest way to avoid an unwanted commitment."),
                         practice: "Rehearse asking for time and declining if the request needs an immediate answer. Use a safe, fictional request."),
                try make(situation: situation, id: "boundary.change-plans", title: "Change an earlier agreement", skills: [.clearing, .requesting],
                         cue: "Tell someone promptly if a low-stakes agreement needs to change. Acknowledge the inconvenience without promising more than you can offer.", prompt: "You agreed to help with an optional weekend gathering, but your schedule changed. How could you raise it?",
                         first: ("I'm sorry, I won't be able to help on Saturday after all.", "Giving a clear update promptly lets the other person make new plans.", "Oh, I was counting on you.", "I understand this makes planning harder. I'm still unavailable Saturday.", "I can help share the request with someone else if that would be useful.",
                                 "Acknowledging the impact is compatible with keeping a changed limit.", "Offering another kind of help is optional and only useful if you can actually provide it."),
                         second: ("My schedule has changed. Can we talk about another arrangement?", "This names the change while leaving room to discuss a workable alternative.", "Could you come for just the first hour?", "Let me check whether that is possible before I promise.", "I can't make any of Saturday. Could we consider another day?",
                                 "Checking before committing avoids repeating an agreement you may not be able to keep.", "A precise availability limit allows both people to consider another arrangement."),
                         practice: "Privately try a clear update, an acknowledgment, and a limit. For serious obligations, seek appropriate support before changing plans.")
            ]
        case .interview:
            return [
                try make(situation: situation, id: "interview.introduction", title: "Introduce yourself in an interview", skills: [.opening, .sharing],
                         cue: "Use a brief structure: what you do, one relevant experience, and why the role interests you.", prompt: "An interviewer asks you to introduce yourself. What could you say first?",
                         first: ("I'm currently developing skills in this area, and one relevant experience is…", "Connecting your current work to a real example gives context.", "Which part of that experience relates to this role?", "I'd highlight the part where I worked on…", "Could I explain the project and my specific contribution?",
                                 "Naming the relevant part of your own work helps the interviewer connect your experience to the role.", "Offering your specific contribution can make a project example more accurate than describing the team as a whole."),
                         second: ("I'd like to start with my background and why this role interests me.", "A simple structure helps keep the introduction focused.", "What interests you about the role?", "I'm interested in the work on…", "I'd like to learn more about how the team approaches…",
                                 "Joining a concrete interest to the role can show why you chose it without overclaiming experience.", "A genuine area you want to learn tells the interviewer what draws you to the work."),
                         practice: "Rehearse a brief introduction using accurate details. You do not need to record it."),
                try make(situation: situation, id: "interview.questions", title: "Ask questions in an interview", skills: [.asking],
                         cue: "Prepare one question about the work and one about expectations. Ask for clarification when needed.", prompt: "Near the end of an interview, you are invited to ask a question. How might you respond?",
                         first: ("What would success look like in the first few months?", "This can help clarify expectations and priorities.", "We would expect you to learn the team's main processes.", "What support is available during that period?", "Which processes would I focus on first?",
                                 "Asking about support helps you understand how the team expects people to learn.", "Asking which processes come first makes the early expectations more concrete."),
                         second: ("Could you tell me more about how the team works together?", "A question about collaboration may help you assess the role.", "We work closely with several other teams.", "How are responsibilities usually divided?", "What does a typical project look like?",
                                 "Clarifying responsibilities helps you understand how work is divided across teams.", "A typical-project question turns a broad answer about collaboration into a specific example."),
                         practice: "Privately prepare two questions relevant to your actual situation. Avoid sharing confidential details."),
                try make(situation: situation, id: "interview.setback", title: "Talk about something that went wrong", skills: [.explaining, .recovering],
                         cue: "One true example: what happened, what you did next, and what you do differently now.", prompt: "An interviewer asks about a time something didn't go to plan. How could you start?",
                         first: ("A project ran late because I asked for help too late.", "Owning one specific thing is clear and honest.", "What did you do when you noticed?", "I told the team and we agreed on a smaller first version.", "I asked a colleague to look at it with me the same day.",
                                 "Explaining a specific action shows how you responded rather than simply describing the problem.", "Naming when and how you sought help makes the example concrete and honest."),
                         second: ("Could I take a moment to pick a good example?", "Asking for a moment can give you time to choose an accurate example.", "Of course, take your time.", "Thank you. I'm thinking of a deadline I missed.", "Thanks. There's one from my last course.",
                                 "Choosing a missed deadline gives you a focused example you can explain with your own facts.", "A course example can be relevant if it illustrates the behavior being asked about."),
                         practice: "Prepare one real example you're comfortable sharing. Leave out names and confidential details."),
                try make(situation: situation, id: "interview.no-experience", title: "Answer about a skill you haven't used", skills: [.answering],
                         cue: "Be honest about experience. Offer a related example or a practical way you have learned something new before.", prompt: "An interviewer asks if you've used a tool that you've never worked with. How could you answer?",
                         first: ("I haven't used that tool yet, but I've worked with something similar.", "A related example can show transferable experience without claiming to know the tool.", "What did you use instead?", "I used a different tool for a similar task. The part I handled was…", "Could I explain a similar problem I solved and how I approached it?",
                                 "Specific, true details clarify what you've actually done.", "A problem example can show your approach without implying the tools are identical."),
                         second: ("I haven't used it before. Could you tell me how your team uses it?", "An honest answer and a focused question help you understand what the job requires.", "We use it to manage projects. How would you approach learning it?", "I'd first learn the team's workflow and practise a small example.", "I'd ask what the essential tasks are and work through the training materials.",
                                 "Starting with the actual workflow keeps the proposed learning plan connected to the work.", "Prioritizing essential tasks makes learning practical rather than promising immediate mastery."),
                         practice: "Practise an honest answer for a fictional unfamiliar tool. Choose a real related experience only if you have one."),
                try make(situation: situation, id: "interview.clarify-question", title: "Clarify an interview question", skills: [.clearing, .listening],
                         cue: "If a question is broad, check which part the interviewer means before choosing an example.", prompt: "An interviewer asks how you handle difficult situations, and you aren't sure what kind of example they want. How might you respond?",
                         first: ("Could you give me a little more context about the kind of situation you mean?", "A request for context helps you answer the question they intended.", "Something where two priorities competed for your time.", "Thanks. I can give an example from a project with two deadlines.", "Could I use an example from my studies rather than work?",
                                 "Choosing a specific example fits the clarified question; use your actual experience.", "Checking whether a study example fits avoids guessing whether they require professional experience."),
                         second: ("Do you mean a difficult task or a disagreement with someone?", "Offering two interpretations makes it easy for them to clarify the question.", "A disagreement with someone would be useful.", "Okay, I'll describe one low-stakes disagreement and what I did.", "Could I take a moment to choose an example I'm comfortable sharing?",
                                 "Naming the type of example establishes the direction without needing to share private details.", "Taking a moment gives you space to choose a relevant, honest example without rushing."),
                         practice: "Privately rehearse a clarification and outline a genuine example using only details you're comfortable sharing.")
            ]
        }
    }
}
