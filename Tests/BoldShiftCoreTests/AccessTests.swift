import Foundation
import Testing
@testable import BoldShiftCore

private func calendar(_ zone: String) -> Calendar {
    var calendar = Calendar(identifier: .gregorian)
    calendar.timeZone = TimeZone(identifier: zone)!
    return calendar
}

@Test func reminderSkipsTodayOnceTheStepIsDone() throws {
    let calendar = calendar("Asia/Tashkent"), time = try #require(ReminderTime(hour: 19, minute: 0))
    let noon = try #require(calendar.date(from: DateComponents(year: 2026, month: 12, day: 29, hour: 12)))
    let open = ReminderPlan.dates(at: time, now: noon, calendar: calendar, doneToday: false)
    let done = ReminderPlan.dates(at: time, now: noon, calendar: calendar, doneToday: true)
    #expect(open.count == 14 && done.count == 14)
    #expect(calendar.component(.day, from: open[0]) == 29)
    #expect(calendar.component(.day, from: done[0]) == 30)
    #expect(done.allSatisfy { calendar.component(.hour, from: $0) == 19 })
}

@Test func reminderStartsTomorrowWhenTheTimeHasPassed() throws {
    let calendar = calendar("Asia/Tashkent"), time = try #require(ReminderTime(hour: 9, minute: 0))
    let noon = try #require(calendar.date(from: DateComponents(year: 2026, month: 12, day: 29, hour: 12)))
    let dates = ReminderPlan.dates(at: time, now: noon, calendar: calendar, doneToday: false)
    #expect(calendar.component(.day, from: dates[0]) == 30)
    #expect(dates.count == 14)
}

@Test func reminderRingsOnceADayThroughAClockChange() throws {
    // 02:30 does not exist in New York on 8 March 2026.
    let calendar = calendar("America/New_York"), time = try #require(ReminderTime(hour: 2, minute: 30))
    let start = try #require(calendar.date(from: DateComponents(year: 2026, month: 3, day: 5, hour: 12)))
    let dates = ReminderPlan.dates(at: time, now: start, calendar: calendar, doneToday: false)
    #expect(Set(dates.map { calendar.startOfDay(for: $0) }).count == 14)
}

@Test func trailAheadNamesWhatComesNext() {
    let first = TrailAhead(completed: 7)
    #expect(first.camps.map(\.number) == [2, 3])
    #expect(first.camps.map(\.first) == [8, 15] && first.camps.map(\.last) == [14, 21])
    #expect(first.moreCamps == 5 && first.restFirst == 22)
    // Free steps still open: Pro still begins at camp 2.
    #expect(TrailAhead(completed: 2) == first)
    // A lapsed plan partway through a camp continues from the next step.
    #expect(TrailAhead(completed: 23).camps.first == .init(number: 4, first: 24, last: 28))
    #expect(TrailAhead(completed: 50).camps.map(\.number) == [8] && TrailAhead(completed: 50).moreCamps == 0)
    #expect(TrailAhead(completed: 57).camps.isEmpty && TrailAhead(completed: 57).restFirst == 58)
}

@Test func lifetimeValueComesFromRealPrices() {
    #expect(LifetimeValue.months(lifetime: 39.99, monthly: 6.99) == 6)
    #expect(LifetimeValue.months(lifetime: 60, monthly: 10) == 6)
    #expect(LifetimeValue.months(lifetime: 5, monthly: 10) == nil)
    #expect(LifetimeValue.months(lifetime: 1000, monthly: 1) == nil)
    #expect(LifetimeValue.months(lifetime: 10, monthly: 0) == nil)
}
