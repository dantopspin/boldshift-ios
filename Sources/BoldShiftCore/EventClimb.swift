import Foundation

/// What someone is most worried about before an event. Picks three of its steps.
public enum EventWorry: String, CaseIterable, Codable, Sendable {
    case forgetting, shaking, judged, questions
}

/// How it went, asked once afterwards, or that it isn't happening. Either one ends the countdown.
public enum EventOutcome: String, Codable, Sendable, CaseIterable {
    case better, expected, harder, cancelled
}

/// Where someone stands before or after the day itself.
public enum EventPhase: Equatable, Sendable {
    case unscheduled, counting(days: Int), today, after(days: Int)
}

/// The days a calendar offers for an event, in whole weeks from this one.
public struct EventDays: Equatable, Sendable {
    /// Two full weeks ahead, whatever today's weekday is.
    public static let reach = 14

    /// Every day drawn. The ones outside `offered` are there only to fill their week.
    public let shown: Range<Int>
    public let offered: ClosedRange<Int>

    /// `weekday` counts from 0, the first day of the user's week. With `weeks`, every day left in them is offered.
    public init(today: Int, weekday: Int, weeks: Int? = nil) {
        let first = today - weekday
        let count = weeks ?? (weekday + Self.reach) / 7 + 1
        shown = first..<(first + count * 7)
        offered = today...(weeks == nil ? today + Self.reach : shown.upperBound - 1)
    }
}

/// A climb towards one real event. Its steps take the next places on one path, so sparks,
/// history, photos and backups follow the same rules as every other step.
public struct EventPlan: Codable, Equatable, Sendable {
    public static let maximumLineBytes = 600
    public static let maximumLineCharacters = 140

    /// Shared by setup and new plan creation; count the trimmed sentence, never cut a grapheme.
    public static func acceptsLine(_ line: String) -> Bool {
        let clean = line.trimmingCharacters(in: .whitespacesAndNewlines)
        return !clean.isEmpty && clean.count <= maximumLineCharacters && clean.utf8.count <= maximumLineBytes
    }
    public let situation: PracticeSituation
    public let worry: EventWorry?
    /// The day of the event in the home timezone. Nil means "later, or not sure".
    public let eventDay: Int?
    public let path: Path
    /// The place of its first step on the path.
    public let firstStep: Int
    public let challengeIDs: [Int]
    /// Their own opening line, when ours didn't fit.
    public let line: String?
    /// Absent until it's over. The plan itself stays, so finished steps keep their words.
    public internal(set) var outcome: EventOutcome? = nil

    public var lastStep: Int { firstStep + challengeIDs.count - 1 }

    func challengeID(at step: Int) -> Int? {
        let index = step - firstStep
        return challengeIDs.indices.contains(index) ? challengeIDs[index] : nil
    }

    var isValid: Bool {
        (1...EventClimb.maximumSteps).contains(challengeIDs.count) && Set(challengeIDs).count == challengeIDs.count &&
        challengeIDs.allSatisfy { $0 > 0 } && firstStep >= 1 && firstStep <= 60 && lastStep <= 60 &&
        (eventDay.map { (-3_000_000...3_000_000).contains($0) } ?? true) &&
        (line.map { !$0.isEmpty && $0.utf8.count <= Self.maximumLineBytes } ?? true)
    }
}

/// One situation's steps, as written in the content file.
struct EventClimb: Decodable, Sendable {
    static let maximumSteps = 12

    struct Step: Decodable, Sendable {
        let id: Int
        let title: String
        let minutes: Int
        let description: String
        let say: String
        /// Says the opening line itself, so their own line replaces ours.
        let opensWithLine: Bool
        let gentle: String
        let alternative: String
        let difficulty: String
        let baseXP: Int
        let skill: Skill?

        var isValid: Bool {
            id > 0 && (1...30).contains(minutes) && (0...1000).contains(baseXP) &&
            ![title, description, say, gentle, alternative].contains(where: \.isEmpty)
        }
    }

    let path: Path
    /// Nine steps for everyone, in the order they are written.
    let steps: [Step]
    /// Three steps for each worry.
    let worries: [String: [Step]]

    var all: [Step] { steps + EventWorry.allCases.flatMap { worries[$0.rawValue] ?? [] } }
    var isValid: Bool {
        steps.count == 9 && Set(worries.keys) == Set(EventWorry.allCases.map(\.rawValue)) &&
        worries.values.allSatisfy { $0.count == 3 } && all.allSatisfy(\.isValid)
    }

    /// The steps that fit in the days left, one a day. The opening line always comes first
    /// and the full run-through is the last to be dropped. Finished steps are never offered again.
    func plan(worry: EventWorry?, room: Int, without done: Set<Int>) -> [Step] {
        let s = steps
        let full: [Step], dropFirst: [Step]
        if let worry, let w = worries[worry.rawValue] {
            // Ten to twelve days hold the extra steps too: ending, the room, two people.
            full = [s[0], s[1], w[0], s[2], s[4], w[1], s[3], s[6], w[2], s[5], s[7], s[8]]
            dropFirst = [s[8], s[6], s[4], s[2], w[2], s[3], w[1], s[5], s[1], w[0], s[7], s[0]]
        } else {
            full = [s[0], s[1], s[2], s[4], s[3], s[6], s[5], s[7], s[8]]
            dropFirst = [s[6], s[4], s[8], s[2], s[3], s[5], s[1], s[7], s[0]]
        }
        let left = full.filter { !done.contains($0.id) }
        let extra = max(left.count - max(room, 0), 0)
        let dropped = Set(dropFirst.map(\.id).filter { !done.contains($0) }.prefix(extra))
        return left.filter { !dropped.contains($0.id) }
    }

    /// Select practice days from the existing draft event bank.
    /// A seven-day program keeps the existing priority logic. Fourteen days
    /// include all nine core steps plus five distinct concern-specific steps.
    func program(worry: EventWorry?, length: PreparationLength) -> [Step] {
        guard length == .fourteen else { return plan(worry: worry, room: length.rawValue, without: []) }
        if let worry {
            var focused = plan(worry: worry, room: 12, without: [])
            let extras = EventWorry.allCases.filter { $0 != worry }.prefix(2).compactMap { worries[$0.rawValue]?.first }
            guard focused.count == 12, extras.count == 2 else { return [] }
            focused.insert(extras[0], at: 5)
            focused.insert(extras[1], at: 9)
            return focused
        }
        let base = plan(worry: nil, room: 9, without: [])
        guard base.count == 9,
              let forgetting = worries[EventWorry.forgetting.rawValue],
              let shaking = worries[EventWorry.shaking.rawValue],
              let judged = worries[EventWorry.judged.rawValue],
              let questions = worries[EventWorry.questions.rawValue],
              forgetting.count == 3, shaking.count == 3, judged.count == 3, questions.count == 3 else { return [] }
        // A balanced plan does not infer a personal worry.
        return [base[0], base[1], forgetting[0], base[2], shaking[0], base[3], judged[0],
                base[4], questions[0], base[5], questions[1], base[6], base[7], base[8]]
    }
}

extension EventClimb.Step {
    /// The step in its place on a path, where it behaves like any other.
    func placed(path: Path, day: Int, situation: String, line: String?) -> Challenge {
        Challenge(id: id, day: day, title: title, description: description, difficulty: difficulty,
                  baseXP: baseXP, category: situation, proTip: "", path: path, gentle: gentle,
                  alternative: alternative, say: opensWithLine ? line ?? say : say, minutes: minutes,
                  scene: situation == PracticeSituation.presentation.rawValue ? .speak : .talk, skill: skill)
    }
}

public extension Curriculum {
    /// Situations with a climb of their own; the others keep the everyday climb.
    func hasClimb(for situation: PracticeSituation) -> Bool { eventClimbs?[situation.rawValue] != nil }

    /// Builds the climb for an event. `today` and `eventDay` are days in the home timezone.
    func eventPlan(situation: PracticeSituation, worry: EventWorry?, eventDay: Int?, today: Int,
                   firstStep: Int = 1, line: String? = nil) -> EventPlan? {
        guard let climb = eventClimbs?[situation.rawValue], (1...60).contains(firstStep) else { return nil }
        guard (-3_000_000...3_000_000).contains(today),
              eventDay.map({ (-3_000_000...3_000_000).contains($0) && $0 >= today }) ?? true else { return nil }
        let clean = line?.trimmingCharacters(in: .whitespacesAndNewlines)
        if let clean, !clean.isEmpty, !EventPlan.acceptsLine(clean) { return nil }
        let room = min(max(eventDay.map { $0 - today } ?? 9, 1), 61 - firstStep)
        let steps = climb.plan(worry: worry, room: room, without: [])
        let plan = EventPlan(situation: situation, worry: worry, eventDay: eventDay, path: climb.path,
                             firstStep: firstStep, challengeIDs: steps.map(\.id),
                             line: clean?.isEmpty == false ? clean : nil)
        return plan.isValid ? plan : nil
    }

    func eventStep(_ plan: EventPlan, at step: Int) -> Challenge? {
        guard let id = plan.challengeID(at: step), eventsByID[id]?.situation == plan.situation.rawValue else { return nil }
        return eventChallenge(id: id, path: plan.path, day: step, line: plan.line)
    }

    /// The first line of the talk: their own, or ours.
    func openingLine(of plan: EventPlan) -> String? {
        eventClimbs?[plan.situation.rawValue]?.steps.first.map { plan.line ?? $0.say }
    }

    /// An event added after setup: the steps they haven't done yet, from the next place on its path.
    /// Nil while another one is still coming up. Someone who has done them all keeps the countdown.
    func addedEvent(for profile: Profile, situation: PracticeSituation, worry: EventWorry?, eventDay: Int?, today: Int) -> EventPlan? {
        guard (-3_000_000...3_000_000).contains(today), profile.eventPhase(today: today) == nil,
              eventDay.map({ (-3_000_000...3_000_000).contains($0) && $0 >= today }) ?? true,
              let climb = eventClimbs?[situation.rawValue], let first = climb.steps.first else { return nil }
        let place = min(profile.progress(for: climb.path).completedCount + 1, 60)
        let blank = EventPlan(situation: situation, worry: worry, eventDay: eventDay, path: climb.path,
                              firstStep: place, challengeIDs: [first.id],
                              line: profile.event?.situation == situation ? profile.event?.line : nil)
        return refilled(blank, profile: profile, eventDay: eventDay, until: eventDay, today: today)
    }

    /// The same event on another day, or with no day yet. Finished steps stay finished, a step
    /// already begun stays next, and the rest are chosen again for the days that are left.
    func movedEvent(of profile: Profile, to eventDay: Int?, today: Int) -> EventPlan? {
        guard (-3_000_000...3_000_000).contains(today), let plan = profile.event, plan.isValid,
              plan.outcome == nil, eventDay.map({ (-3_000_000...3_000_000).contains($0) && $0 >= today }) ?? true
        else { return nil }
        return refilled(plan, profile: profile, eventDay: eventDay, until: eventDay, today: today)
    }

    /// Days went by without a step: the plan that still fits, or nil when nothing needs to change.
    func refittedEvent(of profile: Profile, today: Int) -> EventPlan? {
        guard (-3_000_000...3_000_000).contains(today), let plan = profile.event, plan.isValid,
              plan.outcome == nil, let day = plan.eventDay else { return nil }
        let progress = profile.progress(for: plan.path)
        let left = max(day - today - (progress.completions.last?.dayOrdinal == today ? 1 : 0), 0)
        guard plan.lastStep - progress.completedCount > left else { return nil }
        let fitted = refilled(plan, profile: profile, eventDay: day, until: max(day, today), today: today)
        return fitted == plan ? nil : fitted
    }

    private func refilled(_ plan: EventPlan, profile: Profile, eventDay: Int?, until: Int?, today: Int) -> EventPlan? {
        guard let climb = eventClimbs?[plan.situation.rawValue] else { return nil }
        let progress = profile.progress(for: plan.path)
        let own = Set(climb.all.map(\.id)), completed = Set(progress.completions.map(\.challengeID))
        // A step that was started holds the next place until it's done (`validateTransition`).
        let begun = progress.assignedChallengeID ?? progress.attempt?.challengeID
        let begunOwn = begun.map(own.contains) ?? false
        let done = completed.union(begun.map { [$0] } ?? [])
        let started = !own.isDisjoint(with: done)
        let doneToday = progress.completions.last?.dayOrdinal == today
        let days = until.map { $0 - today - (doneToday ? 1 : 0) } ?? (9 - completed.intersection(own).count)
        let room = max(days - (begun == nil ? 0 : 1), started ? 0 : 1)
        let next = (begunOwn ? [begun].compactMap(\.self) : [])
            + climb.plan(worry: plan.worry, room: room, without: done).map(\.id)
        // Its finished steps stay in the plan, so it still knows which were its own.
        let ids = progress.completions.map(\.challengeID)
        let end = next.isEmpty ? (ids.lastIndex(where: own.contains).map { $0 + 1 } ?? ids.count) : ids.count
        let kept = begun != nil && !begunOwn && !next.isEmpty ? [] : Array(ids[..<end].reversed().prefix(while: own.contains).reversed())
        let first = end - kept.count + 1 + (begun != nil && !begunOwn && !next.isEmpty ? 1 : 0)
        let result = EventPlan(situation: plan.situation, worry: plan.worry, eventDay: eventDay, path: plan.path,
                               firstStep: first, challengeIDs: Array((kept + next).prefix(max(61 - first, 0))), line: plan.line)
        return result.isValid ? result : nil
    }

    /// How many of the plan's steps were picked for the worry.
    func worrySteps(in plan: EventPlan) -> Int {
        guard let worry = plan.worry, let steps = eventClimbs?[plan.situation.rawValue]?.worries[worry.rawValue] else { return 0 }
        return plan.challengeIDs.filter { id in steps.contains { $0.id == id } }.count
    }

    /// Whether the whole thing, start to end, is the plan's last step. Nil when there was no room for it.
    func endsWithRunThrough(_ plan: EventPlan) -> Bool? {
        guard let steps = eventClimbs?[plan.situation.rawValue]?.steps, steps.count == 9, plan.challengeIDs.contains(steps[7].id) else { return nil }
        return plan.challengeIDs.last == steps[7].id
    }

    internal func eventChallenge(id: Int, path: Path, day: Int, line: String?) -> Challenge? {
        guard let event = eventsByID[id], event.path == path else { return nil }
        return event.step.placed(path: path, day: day, situation: event.situation, line: line)
    }
}

public extension Profile {
    /// After a week, return to the everyday heading if nothing remains to manage.
    /// If preparation is still pending, keep a quiet way to move or close the event.
    func eventPhase(today: Int) -> EventPhase? {
        guard (-3_000_000...3_000_000).contains(today), let event, event.isValid, event.outcome == nil else { return nil }
        guard let day = event.eventDay else {
            return progress(for: event.path).completedCount < event.lastStep ? .unscheduled : nil
        }
        switch day - today {
        case 1...: return .counting(days: day - today)
        case 0: return .today
        case -7 ... -1: return .after(days: today - day)
        default: return eventStepsLeft > 0 ? .after(days: today - day) : nil
        }
    }
    /// The plan's steps still to do.
    var eventStepsLeft: Int { event.map(stepsLeft) ?? 0 }
    func stepsLeft(in plan: EventPlan) -> Int {
        max(plan.lastStep - max(progress(for: plan.path).completedCount, plan.firstStep - 1), 0)
    }

    /// Saves a plan made with `addedEvent`. It doesn't change the path they're on.
    mutating func addEvent(situation: PracticeSituation, worry: EventWorry?, eventDay: Int?, today: Int, curriculum: Curriculum) throws {
        guard let plan = curriculum.addedEvent(for: self, situation: situation, worry: worry, eventDay: eventDay, today: today)
        else { throw JourneyError.unavailable }
        var next = self
        // One of another kind with steps on a climb is kept, so those steps keep their words and their place.
        if let previous = event, previous.situation != situation {
            let progress = progress(for: previous.path)
            let held = progress.completions.map(\.challengeID) + [progress.assignedChallengeID ?? progress.attempt?.challengeID].compactMap(\.self)
            if held.contains(where: { curriculum.eventsByID[$0]?.situation == previous.situation.rawValue }) {
                var past = previous
                past.outcome = previous.outcome ?? .cancelled
                next.earlierEventRecords = earlierEvents.filter { $0.situation != previous.situation } + [past]
            }
        }
        next.event = plan
        try curriculum.validateHistory(next)
        self = next
    }

    mutating func moveEvent(to eventDay: Int?, today: Int, curriculum: Curriculum) throws {
        guard let moved = curriculum.movedEvent(of: self, to: eventDay, today: today) else { throw JourneyError.unavailable }
        event = moved
    }
    mutating func refitEvent(today: Int, curriculum: Curriculum) {
        if let fitted = curriculum.refittedEvent(of: self, today: today) { event = fitted }
    }
    /// Said once. The steps, sparks and notes stay; the climb goes back to its everyday steps.
    mutating func closeEvent(_ outcome: EventOutcome) throws {
        guard event != nil, event?.outcome == nil else { throw JourneyError.unavailable }
        event?.outcome = outcome
    }

    /// First launch with an event: the setup, the climb and, once it's done, the first step
    /// go into one profile, so there is one write and no half-finished state.
    static func startingEvent(timezoneID: String, exerciseSeed: UInt64?, plan: EventPlan,
                              firstStep done: (expected: Nerves?, felt: Nerves?)?,
                              curriculum: Curriculum, now: Date) throws -> Profile {
        var profile = try Profile(timezoneID: timezoneID, selectedPath: plan.path, preference: .standard,
                                  preferredSituation: plan.situation, exerciseSeed: exerciseSeed)
        guard plan.firstStep == 1, plan.isValid else { throw JourneyError.unavailable }
        profile.event = plan
        if let done {
            guard let step = curriculum.resolved(profile: profile, path: plan.path, day: 1) else { throw JourneyError.unavailable }
            let today = try DayPolicy(timezoneID: timezoneID).ordinal(at: now)
            try profile.mutate(plan.path) {
                try $0.begin(step, variant: .standard, today: today, entitled: false, expected: done.expected)
                try $0.complete(step, today: today, entitled: false)
                if let felt = done.felt { try $0.recordNerves(challengeID: step.id, felt: felt) }
            }
        }
        try curriculum.validateHistory(profile)
        return profile
    }
}
