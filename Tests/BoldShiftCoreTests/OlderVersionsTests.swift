import Foundation
import Testing
@testable import BoldShiftCore

/// Files saved by each older version's own code, with made-up progress. Updating the app must
/// keep every completed step, let an open step be finished, and still make a backup.
private let folder = URL(fileURLWithPath: #filePath).deletingLastPathComponent().appendingPathComponent("Fixtures/OlderVersions")

@Test(arguments: ["v1-climb", "v2-climb", "v3-climb", "v4-climb", "v5-climb", "v6-climb",
                  "v3-event", "v4-event", "v5-repeat", "v6-repeat"])
func aFileFromAnOlderVersionKeepsEveryStep(_ name: String) async throws {
    let root = folder.deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
    let curriculum = try Curriculum.load(Data(contentsOf: root.appendingPathComponent("Content/content.json")))
    let place = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    try FileManager.default.createDirectory(at: place, withIntermediateDirectories: true)
    defer { try? FileManager.default.removeItem(at: place) }
    let url = place.appendingPathComponent("progress.json")
    let old = try Data(contentsOf: folder.appendingPathComponent(name + ".json"))
    try old.write(to: url)

    let store = try ProgressStore(url: url, curriculum: curriculum)
    #expect(await !store.openedSecondCopy)
    var profile = await store.snapshot()
    let kept = Path.allCases.flatMap { profile.progress(for: $0).completions.map(\.challengeID) }
    #expect(!kept.isEmpty)
    #expect(kept.sorted() == completedIDs(try JSONSerialization.jsonObject(with: old)).sorted())

    let today = try DayPolicy(timezoneID: "Asia/Aqtobe").ordinal(at: Date(timeIntervalSince1970: 1_798_540_000))
    for path in Path.allCases where profile.progress(for: path).completedCount < 60 {
        let done = profile.progress(for: path).completedCount
        let step = try #require(curriculum.resolved(profile: profile, path: path, day: done + 1))
        try await store.transaction {
            try $0.mutate(path) {
                if $0.attempt == nil { try $0.begin(step, variant: .gentle, today: today, entitled: true) }
                _ = try $0.complete(step, today: today, entitled: true)
            }
        }
        profile = await store.snapshot()
        #expect(profile.progress(for: path).completedCount == done + 1)
    }
    let reopened = try ProgressStore(url: url, curriculum: curriculum)
    #expect(await reopened.snapshot() == profile)
    #expect(try ProgressStore.validateBackup(await reopened.exportBackup(), curriculum: curriculum) == profile)
}

private func completedIDs(_ value: Any) -> [Int] {
    if let item = value as? [String: Any] {
        if let done = item["completions"] as? [[String: Any]] { return done.compactMap { $0["challengeID"] as? Int } }
        return item.values.flatMap(completedIDs)
    }
    return (value as? [Any])?.flatMap(completedIDs) ?? []
}
