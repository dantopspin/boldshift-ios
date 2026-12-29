import Foundation

/// What someone is most worried about before an event. Picks three of its steps.
public enum EventWorry: String, CaseIterable, Codable, Sendable {
    case forgetting, shaking, judged, questions
}

/// A climb towards one real event. Its steps take the next places on one path, so sparks,
/// history, photos and backups follow the same rules as every other step.
public struct EventPlan: Codable, Equatable, Sendable {
    public static let maximumLineBytes = 600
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
    /// and the full run-through is the last to be dropped.
    func plan(worry: EventWorry?, daysLeft: Int?) -> [Step] {
        let s = steps
        let full: [Step], dropFirst: [Step]
        if let worry, let w = worries[worry.rawValue] {
            // Ten to twelve days hold the extra steps too: ending, the room, two people.
            full = [s[0], s[1], w[0], s[2], s[4], w[1], s[3], s[6], w[2], s[5], s[7], s[8]]
            dropFirst = [s[8], s[6], s[4], s[2], w[2], s[3], w[1], s[5], s[1], w[0], s[7]]
        } else {
            full = [s[0], s[1], s[2], s[4], s[3], s[6], s[5], s[7], s[8]]
            dropFirst = [s[6], s[4], s[8], s[2], s[3], s[5], s[1], s[7]]
        }
        let room = min(max(daysLeft ?? 9, 1), full.count)
        let dropped = Set(dropFirst.prefix(full.count - room).map(\.id))
        return full.filter { !dropped.contains($0.id) }
    }
}

extension EventClimb.Step {
    /// The step in its place on a path, where it behaves like any other.
    func placed(path: Path, day: Int, situation: String, line: String?) -> Challenge {
        Challenge(id: id, day: day, title: title, description: description, difficulty: difficulty,
                  baseXP: baseXP, category: situation, proTip: "", path: path, gentle: gentle,
                  alternative: alternative, say: opensWithLine ? line ?? say : say, minutes: minutes)
    }
}

public extension Curriculum {
    /// Situations with a climb of their own; the others keep the everyday climb.
    func hasClimb(for situation: PracticeSituation) -> Bool { eventClimbs?[situation.rawValue] != nil }

    /// Builds the climb for an event. `today` and `eventDay` are days in the home timezone.
    func eventPlan(situation: PracticeSituation, worry: EventWorry?, eventDay: Int?, today: Int,
                   firstStep: Int = 1, line: String? = nil) -> EventPlan? {
        guard let climb = eventClimbs?[situation.rawValue], (1...60).contains(firstStep) else { return nil }
        if let eventDay, eventDay < today { return nil }
        let clean = line?.trimmingCharacters(in: .whitespacesAndNewlines)
        let steps = climb.plan(worry: worry, daysLeft: eventDay.map { $0 - today }).prefix(61 - firstStep)
        let plan = EventPlan(situation: situation, worry: worry, eventDay: eventDay, path: climb.path,
                             firstStep: firstStep, challengeIDs: steps.map(\.id),
                             line: clean?.isEmpty == false ? clean : nil)
        return plan.isValid ? plan : nil
    }

    func eventStep(_ plan: EventPlan, at step: Int) -> Challenge? {
        plan.challengeID(at: step).flatMap { eventChallenge(id: $0, path: plan.path, day: step, line: plan.line) }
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
        for (situation, climb) in eventClimbs ?? [:] where climb.path == path {
            if let step = climb.all.first(where: { $0.id == id }) {
                return step.placed(path: path, day: day, situation: situation, line: line)
            }
        }
        return nil
    }
}

public extension Profile {
    /// First launch with an event: the setup, the climb and, once it's done, the first step
    /// go into one profile, so there is one write and no half-finished state.
    static func startingEvent(timezoneID: String, exerciseSeed: UInt64?, plan: EventPlan,
                              firstStep done: (expected: Nerves, felt: Nerves)?,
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
                try $0.recordNerves(challengeID: step.id, felt: done.felt)
            }
        }
        try curriculum.validateHistory(profile)
        return profile
    }
}
