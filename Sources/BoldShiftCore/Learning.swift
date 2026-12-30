import Foundation

/// What a step practises. Every exercise has one main skill, so practice adds up to something
/// that can be named. It's a label for what was done, never a measure of the person.
public enum Skill: String, CaseIterable, Codable, Sendable {
    case settling, exchanges, reaching, starting, asking, keeping, listening, sharing, thanking, ending
    case time, clearly, point, explaining, opening, recovering, answering, presenting, preparing, unscripted
    case joining, choosing, wanting, requesting, declining, limits, disagreeing, clearing, middle, feedback
}

/// One minute with Pip before a step: an idea, three ways to try it, and why it works.
/// No choice is better than another, and nothing about it is scored.
public struct Lesson: Codable, Equatable, Sendable {
    public struct Choice: Codable, Equatable, Sendable {
        public let text: String
        public let reply: String
    }
    public let idea: String
    public let more: String
    public let prompt: String
    public let choices: [Choice]
    public let why: String
    public let because: String

    var isValid: Bool {
        choices.count == 3 && Set(choices.map(\.text)).count == 3 &&
        !([idea, more, prompt, why, because] + choices.flatMap { [$0.text, $0.reply] }).contains(where: \.isEmpty)
    }
}

/// An idea from an earlier step that fits the one ahead.
public struct LessonRecall: Equatable, Sendable {
    public let idea: String
    public let step: Int
    public let path: Path
}

/// Why Pip picked this one of a step's two exercises. Said only when it really decided.
public enum PickReason: Equatable, Sendable {
    case newSkill(Skill)
    /// The step it was last practised on.
    case notSince(Skill, step: Int)
}

/// How often one skill was practised, from finished steps and repeat plans.
public struct SkillPractice: Equatable, Sendable, Identifiable {
    public let skill: Skill
    public let count: Int
    public let lastDay: Int
    public var id: Skill { skill }
}

extension Curriculum {
    public func lesson(for challenge: Challenge) -> Lesson? { lessons?[String(challenge.id)] }

    /// The line they took from this step's lesson.
    public func chosenLine(for challenge: Challenge, profile: Profile) -> String? {
        guard let lesson = lesson(for: challenge), let index = profile.chosenLines?[String(challenge.id)],
              lesson.choices.indices.contains(index) else { return nil }
        return lesson.choices[index].text
    }

    /// The newest finished lesson on the same skill, on any path.
    public func recall(for challenge: Challenge, profile: Profile) -> LessonRecall? {
        guard let skill = challenge.skill, lesson(for: challenge) == nil else { return nil }
        var found: (day: Int, recall: LessonRecall)?
        for path in Path.allCases {
            for (index, item) in profile.progress(for: path).completions.enumerated() where item.dayOrdinal > found?.day ?? .min {
                guard profile.chosenLines?[String(item.challengeID)] != nil, let earlier = exercise(path: path, id: item.challengeID),
                      earlier.skill == skill, let lesson = lesson(for: earlier) else { continue }
                found = (item.dayOrdinal, LessonRecall(idea: lesson.idea, step: index + 1, path: path))
            }
        }
        return found?.recall
    }

    /// The next step when nobody has chosen: the exercise whose skill is new on this path, or was
    /// practised longest ago. A tie keeps the seeded order. It uses only finished steps, which never
    /// change, so the step someone has seen can't turn into another one.
    func pick(profile: Profile, path: Path, day: Int) -> (challenge: Challenge, reason: PickReason?)? {
        guard let seeded = offered(path: path, day: day, seed: profile.exerciseSeed) else { return nil }
        let options = candidates(path: path, day: day), completions = profile.progress(for: path).completions
        guard profile.exerciseSeed != nil, options.count == 2, day == completions.count + 1,
              let a = options[0].skill, let b = options[1].skill, a != b else { return (seeded, nil) }
        func last(_ skill: Skill) -> Int {
            (completions.lastIndex { exercise(path: path, id: $0.challengeID)?.skill == skill } ?? -1) + 1
        }
        let steps = [last(a), last(b)]
        guard steps[0] != steps[1] else { return (seeded, nil) }
        let index = steps[0] < steps[1] ? 0 : 1, skill = [a, b][index]
        return (options[index], steps[index] == 0 ? .newSkill(skill) : .notSince(skill, step: steps[index]))
    }

    /// Why the step ahead is the one it is; nil when they chose it, or when chance did.
    public func pickReason(for next: Challenge, profile: Profile) -> PickReason? {
        guard !profile.pickedNext(for: next.path), let pick = pick(profile: profile, path: next.path, day: next.day),
              pick.challenge.id == next.id else { return nil }
        return pick.reason
    }

    /// Skills practised in the last `days` days, today included; all of them without a limit. Most practised first.
    public func skillsPractised(_ profile: Profile, today: Int, days: Int? = nil) -> [SkillPractice] {
        guard (-3_000_000...3_000_000).contains(today) else { return [] }
        let range = (days.map { today - $0 + 1 } ?? .min)...today
        var found: [Skill: (count: Int, last: Int)] = [:]
        func add(_ id: Int, _ path: Path, _ day: Int) {
            guard range.contains(day), let skill = exercise(path: path, id: id)?.skill else { return }
            let old = found[skill] ?? (0, .min)
            found[skill] = (old.count + 1, max(old.last, day))
        }
        for path in Path.allCases {
            for item in profile.progress(for: path).completions { add(item.challengeID, path, item.dayOrdinal) }
        }
        for run in profile.repeatPlans {
            guard let path = eventClimbs?[run.situation.rawValue]?.path else { continue }
            for (id, day) in zip(run.stepIDs, run.doneDays) { add(id, path, day) }
        }
        return found.map { SkillPractice(skill: $0.key, count: $0.value.count, lastDay: $0.value.last) }
            .sorted { ($0.count, $0.lastDay, $1.skill.rawValue) > ($1.count, $1.lastDay, $0.skill.rawValue) }
    }

    /// The last 30 days across every path. Counts only: no trend, no score, nothing about days without a step.
    public func practiceMonth(_ profile: Profile, today: Int) -> PracticeMonth {
        guard (-3_000_000...3_000_000).contains(today) else { return PracticeMonth(skills: [], forReal: 0, inPrivate: 0, before: nil) }
        let days = PracticeMonth.days
        let done = Path.allCases.flatMap { profile.progress(for: $0).completions }
        let again = profile.repeatPlans.flatMap(\.doneDays)
        let all = done.map(\.dayOrdinal) + again
        let now = (today - days + 1)...today, before = (today - 2 * days + 1)...(today - days)
        let inPrivate = done.filter { now.contains($0.dayOrdinal) && $0.variant == .alternative }.count
        // The 30 days before are only comparable once they were there for all of them.
        let comparable = all.min().map { $0 <= before.lowerBound } ?? false
        return PracticeMonth(skills: skillsPractised(profile, today: today, days: days),
                             forReal: all.filter(now.contains).count - inPrivate, inPrivate: inPrivate,
                             before: comparable ? all.filter(before.contains).count : nil)
    }

    /// Times a skill was practised in finished steps, up to now.
    public func timesPractised(_ skill: Skill, profile: Profile) -> Int {
        skillsPractised(profile, today: 3_000_000).first { $0.skill == skill }?.count ?? 0
    }
}

public struct PracticeMonth: Equatable, Sendable {
    public static let days = 30
    public let skills: [SkillPractice]
    /// Steps done with people, and ones done in their private version.
    public let forReal: Int
    public let inPrivate: Int
    /// Steps in the 30 days before; nil until they have been here for 60.
    public let before: Int?
    public var steps: Int { forReal + inPrivate }
}

extension Profile {
    /// Keeps the line for the step it was learned for. It changes no progress.
    public mutating func chooseLine(_ index: Int, for challenge: Challenge, curriculum: Curriculum) throws {
        guard let lesson = curriculum.lesson(for: challenge), lesson.choices.indices.contains(index) else { throw JourneyError.unavailable }
        chosenLines = (chosenLines ?? [:]).merging([String(challenge.id): index]) { $1 }
    }
}

// MARK: - Doing an event's steps again

/// A second time through an event's steps, for the next interview or after the summit. It takes no
/// place on the climb, so it can't earn a step or a spark twice. One a day, one plan at a time.
public struct RepeatPlan: Codable, Equatable, Identifiable, Sendable {
    public static let maximumCount = 200
    public let id: UUID
    public let situation: PracticeSituation
    /// The day of the event; nil means "later, or not sure".
    public let eventDay: Int?
    public let createdDay: Int
    public let stepIDs: [Int]
    /// The day each step was done, in the order of `stepIDs`.
    public internal(set) var doneDays: [Int] = []
    public internal(set) var stoppedDay: Int?

    public var stepsLeft: Int { stepIDs.count - doneDays.count }
    /// Finished, stopped, or past its day.
    public func isOpen(today: Int) -> Bool {
        stoppedDay == nil && stepsLeft > 0 && (eventDay.map { today <= $0 } ?? true)
    }
    public func doneToday(_ today: Int) -> Bool { doneDays.last.map { $0 >= today } ?? false }

    var isValid: Bool {
        let days = -3_000_000...3_000_000
        return (1...EventClimb.maximumSteps).contains(stepIDs.count) && Set(stepIDs).count == stepIDs.count &&
            stepIDs.allSatisfy { $0 > 0 } && doneDays.count <= stepIDs.count &&
            ([createdDay] + doneDays + [eventDay, stoppedDay].compactMap(\.self)).allSatisfy(days.contains) &&
            (doneDays.first.map { $0 >= createdDay } ?? true) && zip(doneDays, doneDays.dropFirst()).allSatisfy { $0 < $1 }
    }
}

extension Curriculum {
    /// The plan for doing an event's steps again: only once the climb itself has none left to give.
    public func repeatPlan(for profile: Profile, situation: PracticeSituation, worry: EventWorry?, eventDay: Int?,
                           today: Int, id: UUID = UUID()) -> RepeatPlan? {
        guard (-3_000_000...3_000_000).contains(today), eventDay.map({ (today...3_000_000).contains($0) }) ?? true,
              profile.openRepeat(today: today) == nil, profile.eventPhase(today: today) == nil,
              let climb = eventClimbs?[situation.rawValue] else { return nil }
        // Asked without the date: a day too close for the climb's own steps doesn't mean they're done.
        if let first = addedEvent(for: profile, situation: situation, worry: worry, eventDay: nil, today: today),
           profile.stepsLeft(in: first) > 0 { return nil }
        let steps = climb.plan(worry: worry, room: max(eventDay.map { $0 - today } ?? 9, 1), without: [])
        let plan = RepeatPlan(id: id, situation: situation, eventDay: eventDay, createdDay: today, stepIDs: steps.map(\.id))
        return plan.isValid ? plan : nil
    }

    /// The step to do now, with the words of the event it's from.
    public func nextStep(of plan: RepeatPlan) -> Challenge? {
        guard plan.stepsLeft > 0, let climb = eventClimbs?[plan.situation.rawValue] else { return nil }
        return eventChallenge(id: plan.stepIDs[plan.doneDays.count], path: climb.path, day: plan.doneDays.count + 1, line: nil)
    }
}

extension Profile {
    public var repeatPlans: [RepeatPlan] { repeatPlanRecords ?? [] }
    public func openRepeat(today: Int) -> RepeatPlan? { repeatPlans.last { $0.isOpen(today: today) } }

    public mutating func startRepeat(situation: PracticeSituation, worry: EventWorry?, eventDay: Int?, today: Int,
                                     entitled: Bool, curriculum: Curriculum, id: UUID = UUID()) throws {
        guard entitled else { throw JourneyError.locked }
        guard repeatPlans.count < RepeatPlan.maximumCount else { throw JourneyError.practiceLimit }
        guard !repeatPlans.contains(where: { $0.id == id }),
              let plan = curriculum.repeatPlan(for: self, situation: situation, worry: worry, eventDay: eventDay, today: today, id: id)
        else { throw JourneyError.unavailable }
        repeatPlanRecords = repeatPlans + [plan]
    }

    /// `step` is the one on screen, so a second tap can't finish the next one too.
    public mutating func finishRepeatStep(id: UUID, step: Int, today: Int, entitled: Bool) throws {
        guard entitled else { throw JourneyError.locked }
        try changeRepeat(id, today: today) { plan in
            guard plan.stepIDs[plan.doneDays.count] == step else { throw JourneyError.unavailable }
            guard !plan.doneToday(today) else { throw JourneyError.alreadyCompletedToday }
            plan.doneDays.append(today)
        }
    }

    /// Stopping never needs Pro, and what was done stays.
    public mutating func stopRepeat(id: UUID, today: Int) throws {
        try changeRepeat(id, today: today) { $0.stoppedDay = today }
    }

    private mutating func changeRepeat(_ id: UUID, today: Int, _ change: (inout RepeatPlan) throws -> Void) throws {
        var plans = repeatPlans
        guard let index = plans.firstIndex(where: { $0.id == id && $0.isOpen(today: today) }) else { throw JourneyError.unavailable }
        try change(&plans[index])
        guard plans[index].isValid else { throw JourneyError.invalidDate }
        repeatPlanRecords = plans
    }
}
