import Foundation
import Testing
@testable import BoldShiftCore

/// What Pip picks for made-up people, and why, compared with a reviewed file. A change to the ranking or the
/// content shows up here as a readable difference. To accept one, look at it, then run once with
/// RECORD_SUGGESTIONS=1; GitHub never records.
@Test func suggestionsMatchTheReviewedOnes() throws {
    let root = URL(fileURLWithPath: #filePath).deletingLastPathComponent()
    let catalog = try Curriculum.load(Data(contentsOf: root.deletingLastPathComponent().deletingLastPathComponent()
        .appendingPathComponent("Content/content.json")))
    var lines: [String] = []
    for path in Path.allCases {
        let goal: PracticeSituation = switch path {
        case .social: .conversation
        case .speaking: .presentation
        case .assertiveness: .boundary
        }
        let people: [(String, UInt64, DifficultyRating?, PracticeSituation?)] = [
            ("steady", 7, nil, nil), ("finds it hard", 41, .hard, nil),
            ("finds it easy", 41, .easy, nil), ("has a goal", 41, nil, goal)
        ]
        for (name, seed, rating, situation) in people {
            let suffix = situation.map { ", goal \($0.rawValue)" } ?? ""
            lines.append("\(path.rawValue), \(name), seed \(seed)\(suffix)")
            var profile = try Profile(timezoneID: "Asia/Shanghai", selectedPath: path, preference: .standard, preferredSituation: situation, exerciseSeed: seed)
            for step in 1...21 {
                let day = 20_000 + step
                let next = try #require(catalog.resolved(profile: profile, path: path, day: step))
                let suggestion = profile.progress(for: path).suggestion(today: day, preference: .standard)
                let why = switch catalog.pickReason(for: next, profile: profile) {
                case .newSkill(let skill)?: "new skill \(skill.rawValue)"
                case .goal(let skill, let goal)?: "\(skill.rawValue) fits \(goal.rawValue)"
                case .lessPractised(let skill, let count)?: "\(skill.rawValue) practised \(count) times"
                case .notSince(let skill, let step)?: "\(skill.rawValue) not since step \(step)"
                case .followsFirst?: "follows the first step"
                case nil: "no reason given"
                }
                lines.append("  \(step). \(next.id) \(next.title) | \(suggestion.variant.rawValue) | \(why)")
                try profile.mutate(path) {
                    let variant = next.supports(suggestion.variant) ? suggestion.variant : .standard
                    try $0.begin(next, variant: variant, today: day, entitled: true)
                    try $0.complete(next, today: day, entitled: true)
                    if let rating { try $0.rate(challengeID: next.id, rating: rating) }
                }
            }
        }
    }
    let now = lines.joined(separator: "\n") + "\n", file = root.appendingPathComponent("Fixtures/suggestions.txt")
    if ProcessInfo.processInfo.environment["RECORD_SUGGESTIONS"] == "1" {
        try FileManager.default.createDirectory(at: file.deletingLastPathComponent(), withIntermediateDirectories: true)
        try now.write(to: file, atomically: true, encoding: .utf8)
    }
    let reviewed = try String(contentsOf: file, encoding: .utf8)
    let changes = now.split(separator: "\n").difference(from: reviewed.split(separator: "\n"))
    #expect(changes.isEmpty, "\(changes.count) lines changed, for example \(changes.first.map { "\($0)" } ?? "")")
}
