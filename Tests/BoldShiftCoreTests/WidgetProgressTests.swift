import Foundation
import Testing
@testable import BoldShiftCore

@Test func widgetSnapshotExpiresAndNeverClaimsACompletionAfterMidnight() throws {
    let now = Date(timeIntervalSince1970: 1_800_000_000)
    let tomorrow = now.addingTimeInterval(12 * 3600)
    let snapshot = try #require(WidgetProgressSnapshot(generatedAt: now, homeDayEndsAt: tomorrow, completedSteps: 60, doneToday: true))
    #expect(snapshot.display(at: now)?.completedSteps == 60)
    #expect(snapshot.display(at: now)?.doneToday == true)
    #expect(snapshot.display(at: tomorrow)?.doneToday == nil)
    #expect(snapshot.display(at: tomorrow)?.completedSteps == 60)
    #expect(snapshot.display(at: now.addingTimeInterval(-1)) == nil)
    #expect(snapshot.display(at: snapshot.expiresAt) == nil)
    #expect(snapshot.timelineDates(from: now) == [now, tomorrow, snapshot.expiresAt])
    #expect(snapshot.timelineDates(from: tomorrow) == [tomorrow, snapshot.expiresAt])
    #expect(snapshot.timelineDates(from: snapshot.expiresAt) == [snapshot.expiresAt])
    #expect(snapshot.display(at: now)?.growth == 1.0 / 3.0)
}

@Test func widgetSnapshotRejectsMalformedAndPrivateFieldsAreAbsent() throws {
    let now = Date(timeIntervalSince1970: 1_800_000_000)
    let end = now.addingTimeInterval(86400)
    let snapshot = try #require(WidgetProgressSnapshot(generatedAt: now, homeDayEndsAt: end, completedSteps: 3, doneToday: false))
    let bytes = try JSONEncoder().encode(snapshot)
    #expect(WidgetProgressSnapshot.decode(bytes) == snapshot)
    let json = try #require(JSONSerialization.jsonObject(with: bytes) as? [String: Any])
    #expect(Set(json.keys) == Set(["schema", "generatedAt", "homeDayEndsAt", "completedSteps", "doneToday"]))
    var invalid = json
    invalid["schema"] = 2
    #expect(WidgetProgressSnapshot.decode(try JSONSerialization.data(withJSONObject: invalid)) == nil)
    invalid = json
    invalid["completedSteps"] = 181
    #expect(WidgetProgressSnapshot.decode(try JSONSerialization.data(withJSONObject: invalid)) == nil)
    #expect(WidgetProgressSnapshot.decode(Data(repeating: 0, count: 2049)) == nil)
    #expect(WidgetProgressSnapshot(generatedAt: now, homeDayEndsAt: end, completedSteps: 0, doneToday: true) == nil)
    #expect(WidgetProgressSnapshot(generatedAt: now, homeDayEndsAt: now, completedSteps: 3, doneToday: false) == nil)
    #expect(WidgetProgressSnapshot(generatedAt: now, homeDayEndsAt: end, completedSteps: -1, doneToday: false) == nil)
    let renewed = try #require(WidgetProgressSnapshot(generatedAt: now.addingTimeInterval(1), homeDayEndsAt: end, completedSteps: 3, doneToday: false))
    #expect(snapshot.matches(renewed))
    let changed = try #require(WidgetProgressSnapshot(generatedAt: now, homeDayEndsAt: end, completedSteps: 4, doneToday: true))
    #expect(!snapshot.matches(changed))
}
