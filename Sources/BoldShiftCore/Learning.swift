import Foundation

/// What a step practises. Every exercise has one main skill, so practice adds up to something
/// that can be named. It's a label for what was done, never a measure of the person.
public enum Skill: String, CaseIterable, Codable, Sendable {
    case settling, exchanges, reaching, starting, asking, keeping, listening, sharing, thanking, ending
    case time, clearly, point, explaining, opening, recovering, answering, presenting, preparing, unscripted
    case joining, choosing, wanting, requesting, declining, limits, disagreeing, clearing, middle, feedback
}

/// The exercise's authored setting, not a claim about what the person did or how confident they felt.
/// General covers flexible or ambiguous instructions; never infer an interaction from a difficulty label.
public enum PracticeContext: String, CaseIterable, Codable, Sendable {
    case interaction, privatePractice, preparation, general
}

struct PracticeContexts: Codable, Equatable, Sendable {
    let standard: PracticeContext
    let gentle: PracticeContext
    let alternative: PracticeContext

    func context(for variant: Variant) -> PracticeContext {
        switch variant {
        case .standard: standard
        case .gentle: gentle
        case .alternative: alternative
        }
    }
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

/// A finished lesson and the choice the person kept. Derived from existing progress;
/// reviewing it does not create another completion or store another answer.
public struct EarnedLesson: Equatable, Sendable, Identifiable {
    public let id: Int
    public let path: Path
    public let step: Int
    public let dayOrdinal: Int
    public let title: String
    public let lesson: Lesson
    public let choice: Lesson.Choice
}

/// Why Pip picked this one of a step's two exercises. Said only when it really decided.
public enum PickReason: Equatable, Sendable {
    case newSkill(Skill)
    /// Matches the situation explicitly chosen in setup or settings.
    case goal(Skill, PracticeSituation)
    case lessPractised(Skill, count: Int)
    /// The step it was last practised on.
    case notSince(Skill, step: Int)
    /// It follows from their first step, in the words written for the pair.
    case followsFirst(String)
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

    public func practiceContext(for challengeID: Int, variant: Variant) -> PracticeContext {
        practiceContexts?[String(challengeID)]?.context(for: variant) ?? .general
    }

    /// The line they took from this step's lesson.
    public func chosenLine(for challenge: Challenge, profile: Profile) -> String? {
        guard let lesson = lesson(for: challenge), let index = profile.chosenLines?[String(challenge.id)],
              lesson.choices.indices.contains(index) else { return nil }
        return lesson.choices[index].text
    }

    /// Private, read-only library of choices from finished steps on all paths.
    /// An uncompleted lesson, unknown exercise or invalid choice never enters it.
    public func earnedLessons(profile: Profile, today: Int) -> [EarnedLesson] {
        guard (-3_000_000...3_000_000).contains(today) else { return [] }
        var items: [EarnedLesson] = []
        for path in Path.allCases {
            for (index, item) in profile.progress(for: path).completions.enumerated() {
                guard (-3_000_000...today).contains(item.dayOrdinal),
                      let challenge = resolved(profile: profile, path: path, day: index + 1),
                      challenge.id == item.challengeID, let lesson = lesson(for: challenge),
                      let choice = profile.chosenLines?[String(challenge.id)],
                      lesson.choices.indices.contains(choice) else { continue }
                items.append(EarnedLesson(id: challenge.id, path: path, step: index + 1,
                                          dayOrdinal: item.dayOrdinal, title: challenge.title,
                                          lesson: lesson, choice: lesson.choices[choice]))
            }
        }
        return items.sorted {
            if $0.dayOrdinal != $1.dayOrdinal { return $0.dayOrdinal > $1.dayOrdinal }
            return $0.id < $1.id
        }
    }

    /// At most one optional refresher, only after two civil days. Prefer the active
    /// path, then rotate by day without recording views or estimating confidence.
    public func suggestedLessonReview(profile: Profile, today: Int) -> EarnedLesson? {
        let eligible = earnedLessons(profile: profile, today: today).filter { today - $0.dayOrdinal >= 2 }
        let matchingPath = eligible.filter { $0.path == profile.selectedPath }
        let choices = matchingPath.isEmpty ? eligible : matchingPath
        guard !choices.isEmpty else { return nil }
        return choices[(today % choices.count + choices.count) % choices.count]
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

    /// The original V5 ordering. Retained solely to recover the exact ID of older explicit swaps.
    func legacyPick(profile: Profile, path: Path, day: Int) -> (challenge: Challenge, reason: PickReason?)? {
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

    /// Rank the two exercises at the next slot, not the whole climb. Never change the difficulty,
    /// infer failure from absence, or use an incomplete attempt as evidence.
    func pick(profile: Profile, path: Path, day: Int) -> (challenge: Challenge, reason: PickReason?)? {
        guard let seeded = offered(path: path, day: day, seed: profile.exerciseSeed) else { return nil }
        // The first days belong together: what they said on day 1 leads to days 2 and 3.
        if let next = followUp(profile: profile, path: path, day: day) {
            return (next.challenge, day == 2 ? .followsFirst(next.first.because) : nil)
        }
        let progress = profile.progress(for: path), options = candidates(path: path, day: day)
        // Setup previews the seeded first exercise. The first win is not conditional on a ranking model.
        guard day > 1, profile.exerciseSeed != nil, day == progress.completedCount + 1,
              options.count == 2, let a = options[0].skill, let b = options[1].skill else { return (seeded, nil) }
        let skills = [a, b]
        let history = progress.completions.compactMap { exercise(path: path, id: $0.challengeID)?.skill }
        let count = skills.map { skill in history.filter { $0 == skill }.count }
        let last = skills.map { skill in
            (progress.completions.lastIndex { exercise(path: path, id: $0.challengeID)?.skill == skill } ?? -1) + 1
        }
        // First diversify into a new skill, then respect the user's stated situation, balance coverage
        // and finally space the less recent skill. A genuine tie keeps the seeded choice.
        if (count[0] == 0) != (count[1] == 0) {
            let i = count[0] == 0 ? 0 : 1
            return (options[i], .newSkill(skills[i]))
        }
        if let goal = profile.preferredSituation {
            let matches = skills.map { Self.fits($0, situation: goal) }
            if matches[0] != matches[1] {
                let i = matches[0] ? 0 : 1
                return (options[i], .goal(skills[i], goal))
            }
        }
        if count[0] != count[1] {
            let i = count[0] < count[1] ? 0 : 1
            return (options[i], .lessPractised(skills[i], count: count[i]))
        }
        if last[0] != last[1] {
            let i = last[0] < last[1] ? 0 : 1
            return (options[i], .notSince(skills[i], step: last[i]))
        }
        return (seeded, nil)
    }

    private static func fits(_ skill: Skill, situation: PracticeSituation) -> Bool {
        let relevant: Set<Skill>
        switch situation {
        case .conversation: relevant = [.starting, .exchanges, .asking, .keeping, .listening, .sharing, .ending, .reaching]
        case .group: relevant = [.joining, .point, .clearly, .listening, .disagreeing, .feedback]
        case .call: relevant = [.opening, .starting, .requesting, .asking, .clearly, .ending, .time]
        case .presentation: relevant = [.opening, .point, .presenting, .explaining, .recovering, .preparing, .clearly, .answering]
        case .boundary: relevant = [.wanting, .choosing, .requesting, .declining, .limits, .disagreeing, .clearing, .middle]
        case .interview: relevant = [.answering, .sharing, .explaining, .opening, .preparing, .recovering, .point]
        }
        return relevant.contains(skill)
    }

    /// Why the step ahead is the one it is; nil when they chose it, or when chance did.
    public func pickReason(for next: Challenge, profile: Profile) -> PickReason? {
        let progress = profile.progress(for: next.path)
        guard !profile.pickedNext(for: next.path), profile.swappedDay(for: next.path) != next.day,
              progress.assignedChallengeID == nil, progress.attempt == nil,
              let pick = pick(profile: profile, path: next.path, day: next.day),
              pick.challenge.id == next.id else { return nil }
        return pick.reason
    }

    /// Skills practised in the last `days` days, today included; all of them without a limit. Most practised first.
    public func skillsPractised(_ profile: Profile, today: Int, days: Int? = nil) -> [SkillPractice] {
        guard (-3_000_000...3_000_000).contains(today) else { return [] }
        guard days.map({ (1...6_000_001).contains($0) }) ?? true else { return [] }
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

    /// The last 30 days across every path, grouped by authored exercise context.
    /// Repeat event steps are preparation, not proof that the actual event took place.
    public func practiceMonth(_ profile: Profile, today: Int) -> PracticeMonth {
        guard (-3_000_000...3_000_000).contains(today) else { return PracticeMonth(skills: [], interaction: 0, inPrivate: 0, preparation: 0, general: 0, before: nil) }
        let days = PracticeMonth.days
        let done = Path.allCases.flatMap { profile.progress(for: $0).completions }
        let again = profile.repeatPlans.flatMap(\.doneDays)
        let all = done.map(\.dayOrdinal) + again
        let now = (today - days + 1)...today, before = (today - 2 * days + 1)...(today - days)
        var counts: [PracticeContext: Int] = [:]
        for item in done where now.contains(item.dayOrdinal) {
            counts[practiceContext(for: item.challengeID, variant: item.variant), default: 0] += 1
        }
        for run in profile.repeatPlans {
            for (id, day) in zip(run.stepIDs, run.doneDays) where now.contains(day) {
                counts[practiceContext(for: id, variant: .standard), default: 0] += 1
            }
        }
        // The 30 days before are only comparable once they were there for all of them.
        let comparable = all.min().map { $0 <= before.lowerBound } ?? false
        return PracticeMonth(skills: skillsPractised(profile, today: today, days: days),
                             interaction: counts[.interaction, default: 0], inPrivate: counts[.privatePractice, default: 0],
                             preparation: counts[.preparation, default: 0], general: counts[.general, default: 0],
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
    /// Counts by authored context; no assertion about how the person actually performed a step.
    public let interaction: Int
    public let inPrivate: Int
    public let preparation: Int
    public let general: Int
    /// Steps in the 30 days before; nil until they have been here for 60.
    public let before: Int?
    public var steps: Int { interaction + inPrivate + preparation + general }
}

extension Profile {
    /// Keeps the line for the step it was learned for. It changes no progress.
    public mutating func chooseLine(_ index: Int, for challenge: Challenge, curriculum: Curriculum) throws {
        guard let lesson = curriculum.lesson(for: challenge), lesson.choices.indices.contains(index) else { throw JourneyError.unavailable }
        chosenLines = (chosenLines ?? [:]).merging([String(challenge.id): index]) { $1 }
    }
}

// MARK: - Doing an event's steps again

/// Practice days, not an expiring calendar or a streak.
public enum PreparationLength: Int, Codable, CaseIterable, Sendable {
    case seven = 7, fourteen = 14
}

/// An off-climb event repeat or flexible preparation program. It takes no place on the
/// climb, so it can't earn a step or a spark twice. One a day, one plan at a time.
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
    /// Nil for existing dated/repeat event plans. A program is flexible and never expires.
    public internal(set) var programLength: PreparationLength? = nil

    public var stepsLeft: Int { stepIDs.count - doneDays.count }
    /// Finished, stopped, or past its day.
    public func isOpen(today: Int) -> Bool {
        today >= createdDay && stoppedDay == nil && stepsLeft > 0 && (eventDay.map { today <= $0 } ?? true)
    }
    public func doneToday(_ today: Int) -> Bool { doneDays.last.map { $0 >= today } ?? false }

    var isValid: Bool {
        let days = -3_000_000...3_000_000
        let sizeFits = programLength.map { eventDay == nil && stepIDs.count == $0.rawValue }
            ?? (1...EventClimb.maximumSteps).contains(stepIDs.count)
        return sizeFits && Set(stepIDs).count == stepIDs.count &&
            stepIDs.allSatisfy { $0 > 0 } && doneDays.count <= stepIDs.count &&
            ([createdDay] + doneDays + [eventDay, stoppedDay].compactMap(\.self)).allSatisfy(days.contains) &&
            (eventDay.map { deadline in deadline >= createdDay && (doneDays.last.map { $0 <= deadline } ?? true) } ?? true) &&
            (stoppedDay.map { stopped in stopped >= createdDay && stopped >= (doneDays.last ?? createdDay) && (eventDay.map { stopped <= $0 } ?? true) } ?? true) &&
            (doneDays.first.map { $0 >= createdDay } ?? true) && zip(doneDays, doneDays.dropFirst()).allSatisfy { $0 < $1 }
    }
}

/// A read-only view of one earned preparation day. Its variant was never
/// recorded, so only expose the exercise, skill and saved civil day.
public struct PreparedPractice: Equatable, Sendable, Identifiable {
    public let id: Int
    public let number: Int
    public let dayOrdinal: Int
    public let title: String
    public let skill: Skill?
}

extension Curriculum {
    /// Resolve only the completed prefix, for both current programs and older
    /// event repeats. No entitlement, progress mutation or history migration.
    public func completedPractices(of plan: RepeatPlan) -> [PreparedPractice] {
        guard plan.isValid, let climb = eventClimbs?[plan.situation.rawValue],
              plan.stepIDs.allSatisfy({ eventsByID[$0]?.situation == plan.situation.rawValue }) else { return [] }
        let records = zip(plan.stepIDs, plan.doneDays).enumerated().compactMap { index, pair -> PreparedPractice? in
            let (id, day) = pair
            guard let step = eventChallenge(id: id, path: climb.path, day: index + 1, line: nil) else { return nil }
            return PreparedPractice(id: id, number: index + 1, dayOrdinal: day, title: step.title, skill: step.skill)
        }
        return records.count == plan.doneDays.count ? records : []
    }

    /// The plan for doing an event's steps again: only once the climb itself has none left to give.
    public func repeatPlan(for profile: Profile, situation: PracticeSituation, worry: EventWorry?, eventDay: Int?,
                           today: Int, id: UUID = UUID()) -> RepeatPlan? {
        guard (-3_000_000...3_000_000).contains(today), eventDay.map({ (today...3_000_000).contains($0) }) ?? true,
              !profile.hasPendingRepeat(today: today), profile.eventPhase(today: today) == nil,
              let climb = eventClimbs?[situation.rawValue] else { return nil }
        // Asked without the date: a day too close for the climb's own steps doesn't mean they're done.
        if let first = addedEvent(for: profile, situation: situation, worry: worry, eventDay: nil, today: today),
           profile.stepsLeft(in: first) > 0 { return nil }
        let steps = climb.plan(worry: worry, room: max(eventDay.map { $0 - today } ?? 9, 1), without: [])
        let plan = RepeatPlan(id: id, situation: situation, eventDay: eventDay, createdDay: today, stepIDs: steps.map(\.id))
        return plan.isValid ? plan : nil
    }

    /// A repeatable, off-climb program is available even before the first summit.
    /// Its days are practice days, so a break doesn't shorten or expire the plan.
    public func preparationPlan(for profile: Profile, situation: PracticeSituation, worry: EventWorry?,
                                length: PreparationLength, today: Int, id: UUID = UUID()) -> RepeatPlan? {
        guard (-3_000_000...3_000_000).contains(today), !profile.hasPendingRepeat(today: today),
              profile.repeatPlans.count < RepeatPlan.maximumCount,
              !profile.repeatPlans.contains(where: { $0.id == id }),
              let climb = eventClimbs?[situation.rawValue] else { return nil }
        let steps = climb.program(worry: worry, length: length)
        let plan = RepeatPlan(id: id, situation: situation, eventDay: nil, createdDay: today,
                              stepIDs: steps.map(\.id), programLength: length)
        return plan.isValid ? plan : nil
    }

    /// Resolve the entire preview against the authored catalog, not a partial list.
    public func preparationSteps(of plan: RepeatPlan) -> [Challenge] {
        guard plan.programLength != nil, plan.isValid,
              let climb = eventClimbs?[plan.situation.rawValue] else { return [] }
        let steps = plan.stepIDs.enumerated().compactMap { index, id -> Challenge? in
            guard eventsByID[id]?.situation == plan.situation.rawValue else { return nil }
            return eventChallenge(id: id, path: climb.path, day: index + 1, line: nil)
        }
        return steps.count == plan.stepIDs.count ? steps : []
    }

    /// The step to do now, with the words of the event it's from.
    public func nextStep(of plan: RepeatPlan) -> Challenge? {
        guard plan.isValid, plan.stepsLeft > 0, let climb = eventClimbs?[plan.situation.rawValue],
              eventsByID[plan.stepIDs[plan.doneDays.count]]?.situation == plan.situation.rawValue else { return nil }
        return eventChallenge(id: plan.stepIDs[plan.doneDays.count], path: climb.path, day: plan.doneDays.count + 1, line: nil)
    }
}

extension Profile {
    public var repeatPlans: [RepeatPlan] { repeatPlanRecords ?? [] }
    public func openRepeat(today: Int) -> RepeatPlan? { repeatPlans.last { $0.isOpen(today: today) } }

    // A clock temporarily set back must not permit creation of a second active plan.
    func hasPendingRepeat(today: Int) -> Bool {
        repeatPlans.contains { $0.stoppedDay == nil && $0.stepsLeft > 0 && ($0.eventDay.map { today <= $0 } ?? true) }
    }

    public mutating func startPreparation(situation: PracticeSituation, worry: EventWorry?, length: PreparationLength,
                                          today: Int, entitled: Bool, curriculum: Curriculum, id: UUID = UUID()) throws {
        guard entitled else { throw JourneyError.locked }
        guard repeatPlans.count < RepeatPlan.maximumCount else { throw JourneyError.practiceLimit }
        guard let plan = curriculum.preparationPlan(for: self, situation: situation, worry: worry,
                                                    length: length, today: today, id: id) else { throw JourneyError.unavailable }
        repeatPlanRecords = repeatPlans + [plan]
    }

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
