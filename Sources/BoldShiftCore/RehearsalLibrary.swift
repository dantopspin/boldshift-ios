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
            RehearsalStep(id: "reply", prompt: follow, format: .dialogue(followOptions)),
            RehearsalStep(id: "private", prompt: practice, format: .guidedPractice)
        ])
    }

    public static func introduction(for path: Path) throws -> RehearsalScript {
        let situation: PracticeSituation
        switch path {
        case .social: situation = .conversation
        case .speaking: situation = .presentation
        case .assertiveness: situation = .boundary
        }
        let source = try script(for: situation)
        return try RehearsalScript(id: "intro." + path.rawValue + ".v1", situation: situation,
                                   title: source.title, steps: Array(source.steps.prefix(2)))
    }
}
