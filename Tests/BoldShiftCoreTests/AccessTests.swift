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

@Test func reminderReplacementBanksNeverOverwriteTheActivePlan() {
    let a = Set(ReminderBank.a.allIDs), b = Set(ReminderBank.b.allIDs)
    let legacy = Set(ReminderBank.legacyIDs)
    #expect(a.count == 15 && b.count == 15)
    #expect(a.isDisjoint(with: b) && a.isDisjoint(with: legacy) && b.isDisjoint(with: legacy))
    #expect(ReminderBank.a.other == .b && ReminderBank.b.other == .a)
    #expect(Set(ReminderBank.ownedIDs) == a.union(b).union(legacy))
}

@Test func renewingKeepsAnInAnHourReminderAndChoosingANewTimeEndsIt() {
    for bank in ReminderBank.allCases {
        let snoozes = Set(ReminderBank.allCases.map(\.snoozeID))
        #expect(snoozes.isDisjoint(with: bank.retiredIDs(keepingSnooze: true)))
        #expect(snoozes.isSubset(of: bank.retiredIDs(keepingSnooze: false)))
        #expect(Set(bank.dailyIDs).isDisjoint(with: bank.retiredIDs(keepingSnooze: false)))
        #expect(Set(bank.other.dailyIDs).isSubset(of: bank.retiredIDs(keepingSnooze: true)))
    }
}

@Test func reminderSilentUntilTheJourneyDayEndsWhenTravelling() throws {
    let local = calendar("America/Los_Angeles"), home = calendar("Asia/Aqtobe")
    let now = try #require(local.date(from: DateComponents(year: 2026, month: 12, day: 29, hour: 8)))
    let quiet = try #require(home.dateInterval(of: .day, for: now)?.end)
    let time = try #require(ReminderTime(hour: 17, minute: 0))
    let dates = ReminderPlan.dates(at: time, now: now, calendar: local, doneToday: true, quietUntil: quiet)
    #expect(dates.count == ReminderPlan.days)
    #expect(dates.allSatisfy { $0 >= quiet && $0 > now })
    // The home day ends before the local date does, so today's local 17:00 is valid.
    #expect(local.isDate(dates[0], inSameDayAs: now))
}

@Test func reminderWordingRotatesWithoutRestartingOnRenewalOrDST() throws {
    let local = calendar("America/New_York")
    let time = try #require(ReminderTime(hour: 19, minute: 0))
    let now = try #require(local.date(from: DateComponents(year: 2026, month: 3, day: 5, hour: 12)))
    let dates = ReminderPlan.dates(at: time, now: now, calendar: local, doneToday: false)
    let tones = dates.map { ReminderPlan.tone(for: $0, calendar: local) }
    #expect(tones.count == 14)
    #expect(Set(tones).count == 4)
    #expect(zip(tones, tones.dropFirst()).allSatisfy { $0.0 != $0.1 })
    let renewed = ReminderPlan.dates(at: time, now: now, calendar: local, doneToday: true)
    #expect(Array(renewed.prefix(13)) == Array(dates.dropFirst()))
    #expect(Array(renewed.prefix(13).map { ReminderPlan.tone(for: $0, calendar: local) }) == Array(tones.dropFirst()))
    let older = try #require(local.date(from: DateComponents(year: 1999, month: 3, day: 1)))
    #expect(ReminderPlan.Tone.allCases.contains(ReminderPlan.tone(for: older, calendar: local)))
}
