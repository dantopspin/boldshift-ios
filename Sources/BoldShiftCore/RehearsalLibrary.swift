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
            first = "Imagine an interviewer asking about a skill you have practiced. How might you begin?"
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

    public static func introduction(for path: Path) throws -> RehearsalScript {
        let situation = defaultSituation(for: path)
        let source = try script(for: situation)
        return try RehearsalScript(id: "intro." + path.rawValue + ".v1", situation: situation,
                                   title: source.title, steps: Array(source.steps.prefix(2)))
    }
}

public struct PracticeRecommendation: Equatable, Sendable {
    public enum Reason: Equatable, Sendable {
        case preferredSituation, pathDefault, gentlerPractice
    }
    public let script: RehearsalScript
    public let reason: Reason
}
public extension RehearsalLibrary {
    /// Explicit situation preference wins over a path default. A gentle
    /// starting preference or last hard rating suggests a shorter rehearsal,
    /// never a mandatory change to difficulty or a journey award.
    static func recommendation(for profile: Profile) throws -> PracticeRecommendation {
        let situation = profile.preferredSituation ?? defaultSituation(for: profile.selectedPath)
        let progress = profile.progress(for: profile.selectedPath)
        let source = try script(for: situation)
        if profile.preference == .gentle || progress.completions.last?.rating == .hard {
            let guided = try RehearsalScript(id: "short." + situation.rawValue + ".v1",
                situation: situation, title: source.title, steps: Array(source.steps.suffix(1)))
            return PracticeRecommendation(script: guided, reason: .gentlerPractice)
        }
        return PracticeRecommendation(script: source, reason: profile.preferredSituation == nil ? .pathDefault : .preferredSituation)
    }

    /// Only a completed canonical step can be revisited. No entitlement
    /// lookup is needed to read earned history; this private exercise cannot
    /// call a progression mutation or award another completion.
    static func revisit(challengeID: Int, path: Path, profile: Profile, curriculum: Curriculum) throws -> RehearsalScript {
        let progress = profile.progress(for: path)
        guard let index = progress.completions.firstIndex(where: { $0.challengeID == challengeID }),
              let challenge = curriculum.challenge(path: path, day: index + 1),
              challenge.id == challengeID,
              let alternative = challenge.text(for: .alternative)
        else { throw JourneyError.unavailable }
        return try RehearsalScript(id: "revisit." + path.rawValue + "." + String(challengeID),
            situation: defaultSituation(for: path), title: challenge.title, steps: [
                RehearsalStep(id: "private", prompt: alternative, format: .guidedPractice)
            ])
    }
}
