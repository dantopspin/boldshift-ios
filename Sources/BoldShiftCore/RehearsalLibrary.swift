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

    /// A two-part message builder. Each combination is grammatical and
    /// intentionally context-dependent rather than graded.
    public static func composition(for situation: PracticeSituation) throws -> RehearsalScript {
        func c(_ id: String, _ text: String, _ perspective: String) -> RehearsalChoice {
            RehearsalChoice(id: id, text: text, perspective: perspective)
        }
        let title: String, prompt: String
        let first: [RehearsalChoice], second: [RehearsalChoice]
        switch situation {
        case .conversation:
            title = "Build a conversation opener"
            prompt = "Imagine greeting a receptive person in a familiar setting. Choose an opening and a follow-up."
            first = [c("hello", "Hi!", "A brief greeting can be enough."), c("nice", "Nice to see you.", "A warm acknowledgment can open a conversation.")]
            second = [c("day", "How has your day been?", "This invites an answer without demanding one."), c("setting", "Have you been here before?", "A shared setting offers a practical topic.")]
        case .group:
            title = "Build a contribution"
            prompt = "In a friendly group discussing a shared activity, combine an opening and a next sentence."
            first = [c("add", "I'd like to add something.", "This signals an intention to contribute."), c("question", "Can I share a thought?", "A request for space can fit a busy discussion.")]
            second = [c("example", "One option might be to start earlier.", "A concrete suggestion invites discussion."), c("clarify", "What time would work for everyone?", "A question can make room for other views.")]
        case .call:
            title = "Build a practical request"
            prompt = "Imagine contacting an office about opening hours. Build a short request."
            first = [c("hello", "Hello.", "A simple greeting is sufficient."), c("thanks", "Thanks for taking my call.", "A courteous opening may suit the context.")]
            second = [c("hours", "Could you tell me your opening hours?", "A specific question makes the purpose clear."), c("weekend", "Are you open this weekend?", "A focused question is useful when you need one detail.")]
        case .presentation:
            title = "Build a clear opening"
            prompt = "Prepare the beginning of a short explanation of a familiar topic."
            first = [c("today", "Today I'd like to share one idea.", "A clear intention helps orient listeners."), c("example", "I'd like to start with an example.", "An example can introduce a concept.")]
            second = [c("summary", "I'll explain the main point first.", "A signpost can organize expectations."), c("questions", "We can discuss questions afterward.", "A suggested structure can help when appropriate.")]
        case .boundary:
            title = "Build a respectful boundary"
            prompt = "An optional request does not fit your plans. Combine a response with an appropriate next step."
            first = [c("limit", "I'm not available today.", "A clear statement communicates your limit."), c("time", "I need time to consider that.", "Taking time avoids an immediate commitment.")]
            second = [c("alternative", "Could we discuss another option?", "An alternative may help if you genuinely want to negotiate."), c("thanks", "Thanks for understanding.", "A courteous closing can be useful, without guaranteeing agreement.")]
        case .interview:
            title = "Build an interview response"
            prompt = "Imagine being asked about a genuine example of a skill. Choose an opening and a way to continue."
            first = [c("example", "I can share an example from a project.", "A relevant example can support your answer."), c("think", "Let me think of a relevant example.", "A pause can help you choose accurately.")]
            second = [c("role", "I'll explain my role and what I learned.", "Describing your actual contribution provides context."), c("detail", "I'll focus on one specific experience.", "A focused example can be easier to follow.")]
        }
        let parts = [CompositionPart(id: "opening", label: "Opening", options: first),
                     CompositionPart(id: "next", label: "Next sentence", options: second)]
        return try RehearsalScript(id: "compose." + situation.rawValue + ".v1", situation: situation, title: title, steps: [
            RehearsalStep(id: "compose", prompt: prompt, format: .composition(parts)),
            RehearsalStep(id: "private", prompt: "Try the message in your preferred communication style, or adapt it privately. Stop whenever you want.", format: .guidedPractice)
        ])
    }

    public static func situationAnalysis(for situation: PracticeSituation) throws -> RehearsalScript {
        func c(_ id: String, _ text: String, _ perspective: String) -> RehearsalChoice {
            RehearsalChoice(id: id, text: text, perspective: perspective)
        }
        let title: String, prompt: String, choices: [RehearsalChoice]
        switch situation {
        case .conversation:
            title = "Explore a short reply"
            prompt = "Someone you know answers your greeting briefly and looks at their bag."
            choices = [c("view1", "They may be busy.", "A practical distraction could explain a short reply."), c("view2", "They may prefer quiet.", "Respecting someone's wish for space is appropriate."), c("view3", "There isn't enough information to know.", "You do not need to resolve another person's motives.")]
        case .group:
            title = "Explore a quiet group"
            prompt = "You offer an idea in a familiar group and no one responds immediately."
            choices = [c("view1", "They may be considering it.", "A pause can be part of a discussion."), c("view2", "They may have missed it.", "A brief clarification might help if the setting is welcoming."), c("view3", "They may disagree.", "A different view is possible; agreement is not required.")]
        case .call:
            title = "Explore a request to repeat"
            prompt = "During a routine call, the listener asks you to repeat a question."
            choices = [c("view1", "The connection may be unclear.", "Technical conditions can affect communication."), c("view2", "They may need a detail.", "Repeating the key point may help."), c("view3", "I cannot tell from that alone.", "You can ask what needs clarification.")]
        case .presentation:
            title = "Explore a follow-up question"
            prompt = "A willing listener asks a follow-up after your short explanation."
            choices = [c("view1", "They may be interested.", "A question can reflect interest."), c("view2", "They may need clarification.", "A concise example might help."), c("view3", "They may have another view.", "You can acknowledge a difference without assuming criticism.")]
        case .boundary:
            title = "Explore an unexpected reply"
            prompt = "After you decline an optional request, the other person pauses."
            choices = [c("view1", "They may need time to adjust.", "A pause does not require you to change your response."), c("view2", "They may have another option.", "You can let them suggest one if appropriate."), c("view3", "I don't need to interpret the pause.", "You can leave the answer as it stands.")]
        case .interview:
            title = "Explore a request for detail"
            prompt = "An imagined interviewer asks for more detail about your example."
            choices = [c("view1", "They may want to understand my role.", "Specific details can clarify your contribution."), c("view2", "They may be checking a requirement.", "Asking what they want to know may help."), c("view3", "The reason is uncertain.", "You can answer accurately without guessing their motives.")]
        }
        return try RehearsalScript(id: "perspective." + situation.rawValue + ".v1", situation: situation, title: title, steps: [
            RehearsalStep(id: "consider", prompt: prompt + " Which interpretation might fit? More than one can be reasonable.", format: .responseSelection(choices)),
            RehearsalStep(id: "reflect", prompt: "Consider another possible explanation. You can also leave the situation unresolved.", format: .guidedPractice)
        ])
    }

    /// One authored response for onboarding, independent of journey rewards.
    /// Explicit situational preference takes precedence over the selected path.
    public static func activationScript(path: Path, preferred: PracticeSituation?) throws -> RehearsalScript {
        let situation = preferred ?? defaultSituation(for: path)
        let source = try script(for: situation)
        return try RehearsalScript(id: "activation." + situation.rawValue + ".v1", situation: situation,
                                   title: source.title, steps: Array(source.steps.prefix(1)))
    }

    public static func introduction(for path: Path) throws -> RehearsalScript {
        let situation = defaultSituation(for: path)
        let source = try script(for: situation)
        return try RehearsalScript(id: "intro." + path.rawValue + ".v1", situation: situation,
                                   title: source.title, steps: Array(source.steps.prefix(2)))
    }
}

public struct PracticeRecommendation: Equatable, Sendable {
    public enum Reason: Equatable, Sendable {
        case preferredSituation, upcomingEvent, pathDefault, gentlerPractice, returning
    }
    public let script: RehearsalScript
    public let reason: Reason
    /// The step this rehearsal goes with, when today's step is still ahead.
    public let step: Challenge?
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
        // Event steps carry their situation; their place on the path says nothing about it.
        if step.say != nil, let situation = PracticeSituation(rawValue: step.category) { return situation }
        switch (step.path, step.id) {
        case (.social, 46), (.social, 1046): return .group
        case (.social, 31...32), (.social, 37), (.social, 43), (.social, 54),
             (.social, 1031...1032), (.social, 1037), (.social, 1043), (.social, 1054): return .boundary
        case (.speaking, 132), (.speaking, 140), (.speaking, 145), (.speaking, 148), (.speaking, 153),
             (.speaking, 1132), (.speaking, 1140), (.speaking, 1145), (.speaking, 1148), (.speaking, 1153):
            // Question-and-answer exercises fit an interview if the person chose one.
            // Otherwise they support speaking in front of an audience.
            return preferred == .interview ? .interview : .presentation
        case (.speaking, 147), (.speaking, 1147): return .group
        // Explicit talks and presentations are not generic phone calls or interviews.
        case (.speaking, 118), (.speaking, 130), (.speaking, 134), (.speaking, 150...151), (.speaking, 160),
             (.speaking, 1118), (.speaking, 1130), (.speaking, 1134), (.speaking, 1150...1151), (.speaking, 1160): return .presentation
        case (.assertiveness, 231...233), (.assertiveness, 236), (.assertiveness, 240), (.assertiveness, 254),
             (.assertiveness, 1231...1233), (.assertiveness, 1236), (.assertiveness, 1240), (.assertiveness, 1254): return .group
        case (.assertiveness, 211...224), (.assertiveness, 227...229), (.assertiveness, 246), (.assertiveness, 252),
             (.assertiveness, 1211...1224), (.assertiveness, 1227...1229), (.assertiveness, 1246), (.assertiveness, 1252): return .boundary
        default:
            return compatibleSituation(preferred, for: step.path) ?? defaultSituation(for: step.path)
        }
    }

    /// Today's step, when it's still ahead, picks the situation; otherwise the
    /// active upcoming event wins over an explicit compatible preference and
    /// the path default. A gentle starting preference or last hard rating suggests a shorter rehearsal,
    /// never a mandatory change to difficulty or a journey award.
    static func recommendation(for profile: Profile, today: Int? = nil, step: Challenge? = nil) throws -> PracticeRecommendation {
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
        let source = try script(for: situation)
        let suggestion = progress.suggestion(today: today ?? Int.max, preference: profile.preference)
        // An explicit private or gentle pace, a break or recent expressed difficulty
        // can offer one shorter part. An abandoned attempt is not a difficulty rating.
        let returning = suggestion.reason == .returning || suggestion.reason == .returningPrivate
        if suggestion.variant != .standard {
            let guided = try RehearsalScript(id: "short." + situation.rawValue + ".v1",
                situation: situation, title: source.title, steps: Array(source.steps.suffix(1)))
            return PracticeRecommendation(script: guided, reason: returning ? .returning : .gentlerPractice, step: matchedStep)
        }
        let reason: PracticeRecommendation.Reason = situation == eventContext ? .upcomingEvent
            : situation == preferred ? .preferredSituation : .pathDefault
        return PracticeRecommendation(script: source, reason: reason, step: matchedStep)
    }

    /// After the summit, unassigned bank exercises can be practised privately.
    /// Never creates a journey attempt or awards another completion.
    static func extraPractice(challengeID: Int, path: Path, profile: Profile, curriculum: Curriculum) throws -> RehearsalScript {
        guard profile.progress(for: path).reachedSummit,
              let exercise = curriculum.unusedExercises(profile: profile, path: path).first(where: { $0.id == challengeID }),
              let prompt = exercise.text(for: .alternative) else { throw JourneyError.unavailable }
        return try RehearsalScript(id: "extra." + path.rawValue + "." + String(challengeID),
            situation: defaultSituation(for: path), title: exercise.title,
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

    // Each opening has its own authored follow-up and two possible replies.
    private typealias Branch = (line: String, feedback: String, prompt: String, reply1: String, reply2: String)

    private static func make(situation: PracticeSituation, id: String, title: String, cue: String,
                             prompt: String, first: Branch, second: Branch, practice: String) throws -> PrepareScenario {
        func reply(_ branch: Branch) -> DialogueReply {
            DialogueReply(prompt: branch.prompt, choices: [
                RehearsalChoice(id: "reply1", text: branch.reply1,
                                perspective: "This keeps the exchange focused on a specific next step. Adapt it to the situation."),
                RehearsalChoice(id: "reply2", text: branch.reply2,
                                perspective: "This offers another possible direction. Choose what fits your circumstances.")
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
        return PrepareScenario(script: script, cue: cue)
    }

    private static func additional(for situation: PracticeSituation) throws -> [PrepareScenario] {
        switch situation {
        case .conversation:
            return [
                try make(situation: situation, id: "conversation.first-meeting", title: "Meet someone new",
                         cue: "Start with a shared setting. Ask one question, and leave room for a short answer.", prompt: "At a university or community event, someone nearby seems open to chatting. How could you start?",
                         first: ("Hello, is this your first time here?", "A shared experience makes the question easy to answer.", "Yes, it is. I don't know many people yet.", "Same here. What brought you to the event?", "I hope you enjoy it. I'll let you settle in."),
                         second: ("Hi, I'm new here. Mind if I introduce myself?", "A brief introduction offers a choice to engage.", "Sure, nice to meet you. I'm just about to find my seat.", "Nice to meet you too. See you around.", "Of course, I'll catch you another time."),
                         practice: "Try an introduction and a polite exit. You can write or say both privately."),
                try make(situation: situation, id: "conversation.reconnect", title: "Reconnect with someone",
                         cue: "A simple greeting is enough. Offer a specific invitation without assuming availability.", prompt: "You want to reconnect with an acquaintance you have not spoken to for a while. What could you say?",
                         first: ("Hi, it's been a while. How have you been?", "This leaves the other person room to respond without pressure.", "Good to hear from you! I've been busy lately.", "No worries. Hope things are going well.", "Would you like to catch up another time?"),
                         second: ("Would you like to grab a coffee sometime? No pressure.", "A clear invitation lets them decide whether it works.", "Thanks for asking. I can't this week.", "Of course. Let me know if another time suits you.", "No problem. Take care!"),
                         practice: "Rehearse a greeting and a response to a declined invitation. You do not need to send a message.")
            ]
        case .group:
            return [
                try make(situation: situation, id: "group.meeting", title: "Contribute in a meeting",
                         cue: "Use a short entry phrase, one point, and a reason. Ask for a later turn if needed.", prompt: "In an ordinary team meeting, you have a suggestion about the shared agenda. What could you say?",
                         first: ("Could I add one suggestion before we move on?", "A clear request helps the group notice that you want a turn.", "Sure, what do you suggest?", "I'd move this item earlier because we need a decision.", "Could we check the deadline before deciding?"),
                         second: ("Could I share a thought after this point?", "Asking for a turn can work when someone else is speaking.", "Yes, let's come back to you after this.", "Thanks. I'll make a quick note.", "Thanks, I can also send a short follow-up if useful."),
                         practice: "Privately practise a one-sentence suggestion and its reason. Notes are welcome."),
                try make(situation: situation, id: "group.disagreement", title: "Disagree in a group",
                         cue: "Acknowledge the idea, explain your concern, then offer an alternative if you have one.", prompt: "A group is choosing an optional plan. You see a practical drawback. How might you contribute?",
                         first: ("I see the benefit. I'm concerned about the timing.", "Separating the idea from the person can keep the discussion focused.", "What timing would work better?", "Could we try a later start?", "Could we check everyone's availability first?"),
                         second: ("I have a different view. Can we consider another option?", "An invitation to compare options leaves space for discussion.", "We don't have much time to decide.", "Could we agree on the most important constraint first?", "I can share my concern briefly and leave the decision to the group."),
                         practice: "Try stating a concern without assigning blame. If the situation is unsafe, you can disengage.")
            ]
        case .call:
            return [
                try make(situation: situation, id: "call.appointment", title: "Ask for an appointment",
                         cue: "Write down the purpose, two possible times and any question you need answered.", prompt: "You want to book a routine appointment with an office. How might you open the call?",
                         first: ("Hello, I'd like to ask about appointment availability.", "A specific purpose helps the other person direct the call.", "We have a slot on Tuesday morning.", "Could you tell me the exact time?", "Is there a later option available?"),
                         second: ("Hello, could you tell me how to book an appointment?", "Asking about the process is useful when you do not know it.", "You can book online or speak to reception.", "Thanks. Could you explain the online option?", "I'd prefer reception if possible."),
                         practice: "Practise a greeting, a time preference and a thank-you. No call is required."),
                try make(situation: situation, id: "call.clarification", title: "Ask for clarification on a call",
                         cue: "Have your reference or notes ready. Ask for one detail at a time and repeat important information.", prompt: "During a routine call, you missed part of an explanation. What could you say?",
                         first: ("Could you repeat the last part, please?", "A specific request makes it easier to repeat the relevant detail.", "Certainly. The form is due on Friday.", "Thanks, so Friday is the deadline?", "Where can I find the form?"),
                         second: ("Could I check that I've understood correctly?", "Summarizing can help reveal misunderstandings.", "Of course, what did you understand?", "I understood that I need to send the form first.", "I'm not sure about the next step. Could you explain it again?"),
                         practice: "Privately rehearse a clarification and a short summary. Use written notes or an accessible contact method.")
            ]
        case .presentation:
            return [
                try make(situation: situation, id: "presentation.opening", title: "Open a presentation",
                         cue: "Tell listeners the topic and why it matters in one or two sentences.", prompt: "You are preparing a short presentation on a topic you know. How could you start?",
                         first: ("Today I'll explain one thing that can help us understand this topic.", "A clear promise gives the audience a reason to listen.", "What will we take away from it?", "You'll have one practical example to use.", "I'll explain the main idea and show a short example."),
                         second: ("I'd like to start with a simple example.", "A relevant example can make an abstract topic concrete.", "How does that example relate to the topic?", "It shows the main issue in a small setting.", "I'll explain the connection before moving on."),
                         practice: "Try your opening and one transition privately, using notes if helpful."),
                try make(situation: situation, id: "presentation.questions", title: "Handle a question after speaking",
                         cue: "Listen to the whole question. Pause, answer what you know, and acknowledge uncertainty.", prompt: "After a practice presentation, a listener asks a question you did not anticipate. How might you respond?",
                         first: ("That's a useful question. Let me think for a moment.", "A pause gives you time to formulate an accurate answer.", "Sure. I'm interested in the practical example.", "I can explain the example I used.", "I may need to check the details before answering fully."),
                         second: ("I don't know that detail yet, but I can explain what I do know.", "Being clear about limits avoids making up an answer.", "Could you tell me which part you are confident about?", "I can explain the part I researched.", "I can share the source I used if that helps."),
                         practice: "Practise one answer you know and one response for a question you cannot answer.")
            ]
        case .boundary:
            return [
                try make(situation: situation, id: "boundary.extra-request", title: "Decline an extra request",
                         cue: "State your capacity clearly. Offer an alternative only if you actually want to.", prompt: "Someone makes a low-stakes optional request, but you do not have time. How could you respond?",
                         first: ("Thanks for asking, but I'm not available today.", "A clear limit gives the other person useful information.", "Could you make an exception just this once?", "I'm afraid I still can't today.", "I can revisit it another day if that helps."),
                         second: ("I can't take that on without changing my other plans.", "Explaining capacity may be useful when responsibilities overlap.", "Is there a smaller part you could do?", "I can check my commitments before agreeing.", "I can't help with this one."),
                         practice: "Try a short limit and a response to a follow-up request. Consider obligations and safety."),
                try make(situation: situation, id: "boundary.feedback", title: "Raise a difficult issue",
                         cue: "Describe the specific behavior, its effect and a reasonable request. Choose a safe setting.", prompt: "In a low-stakes shared project, a repeated interruption makes it difficult to finish explaining your idea. How might you raise it?",
                         first: ("Could I finish my point before we discuss it?", "A specific request focuses on what would help right now.", "Oh, sorry. Go ahead.", "Thanks. I'll keep it brief.", "Thanks, I'd like to finish this example."),
                         second: ("I've noticed I sometimes lose my turn. Could we take turns?", "Describing the pattern and a request can support a practical discussion.", "I didn't realize that was happening.", "Thanks for listening. Taking turns would help.", "Could we try leaving a pause before the next person speaks?"),
                         practice: "Rehearse a specific request privately. If raising the issue could be unsafe, seek support or choose another option.")
            ]
        case .interview:
            return [
                try make(situation: situation, id: "interview.introduction", title: "Introduce yourself in an interview",
                         cue: "Use a brief structure: what you do, one relevant experience, and why the role interests you.", prompt: "An interviewer asks you to introduce yourself. What could you say first?",
                         first: ("I'm currently developing skills in this area, and one relevant experience is…", "Connecting your current work to a real example gives context.", "Which part of that experience relates to this role?", "I'd highlight the part where I worked on…", "Could I explain the project and my specific contribution?"),
                         second: ("I'd like to start with my background and why this role interests me.", "A simple structure helps keep the introduction focused.", "What interests you about the role?", "I'm interested in the work on…", "I'd like to learn more about how the team approaches…"),
                         practice: "Rehearse a brief introduction using accurate details. You do not need to record it."),
                try make(situation: situation, id: "interview.questions", title: "Ask questions in an interview",
                         cue: "Prepare one question about the work and one about expectations. Ask for clarification when needed.", prompt: "Near the end of an interview, you are invited to ask a question. How might you respond?",
                         first: ("What would success look like in the first few months?", "This can help clarify expectations and priorities.", "We would expect you to learn the team's main processes.", "What support is available during that period?", "Which processes would I focus on first?"),
                         second: ("Could you tell me more about how the team works together?", "A question about collaboration may help you assess the role.", "We work closely with several other teams.", "How are responsibilities usually divided?", "What does a typical project look like?"),
                         practice: "Privately prepare two questions relevant to your actual situation. Avoid sharing confidential details.")
            ]
        }
    }
}
