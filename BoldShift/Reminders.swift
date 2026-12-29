import SwiftUI
import UIKit
import Observation
import UserNotifications

/// The daily reminder. The chosen time lives in UserDefaults; what iOS holds is one-off
/// reminders for the next two weeks (`ReminderPlan`), renewed whenever the app opens or a
/// step is done. That keeps it quiet on days already done, and after two weeks away it stops.
@MainActor @Observable
final class ReminderManager {
    private(set) var scheduled: ReminderTime? = ReminderManager.saved
    private(set) var busy = false
    private(set) var message: String?
    @ObservationIgnored private var lastPlan: String?
    @ObservationIgnored private var pendingRenewal: (done: Bool, quietUntil: Date?)?
    private(set) var needsSettings = false

    nonisolated static let timeKey = "reminder.time", savedCueKey = "reminder.savedCue", offeredKey = "reminder.offered"
    nonisolated static let categoryID = "boldshift.daily", snoozeCategoryID = "boldshift.snooze"
    nonisolated static let openAction = "open", laterAction = "later"
    nonisolated static let activeKey = "reminder.activePlan", quietKey = "reminder.quietUntil"
    nonisolated static let tokenKey = "plan"

    nonisolated static func activePlan() -> (bank: ReminderBank, token: String)? {
        guard let value = UserDefaults.standard.dictionary(forKey: activeKey),
              let raw = value["bank"] as? String, let bank = ReminderBank(rawValue: raw),
              let token = value["token"] as? String else { return nil }
        return (bank, token)
    }

    private func saveQuiet(until date: Date?) {
        if let date { UserDefaults.standard.set(date, forKey: Self.quietKey) }
        else { UserDefaults.standard.removeObject(forKey: Self.quietKey) }
    }

    private func finishOperation() {
        busy = false
        if pendingRenewal != nil {
            Task {
                guard !busy, let pending = pendingRenewal else { return }
                pendingRenewal = nil
                await renew(doneToday: pending.done, quietUntil: pending.quietUntil)
            }
        }
    }

    private static var saved: ReminderTime? {
        guard let minutes = UserDefaults.standard.object(forKey: timeKey) as? Int else { return nil }
        return ReminderTime(hour: minutes / 60, minute: minutes % 60)
    }
    private func save(_ time: ReminderTime?, cue: String) {
        scheduled = time
        if let time {
            UserDefaults.standard.set(time.hour * 60 + time.minute, forKey: Self.timeKey)
            UserDefaults.standard.set(cue, forKey: Self.savedCueKey)
        } else {
            UserDefaults.standard.removeObject(forKey: Self.timeKey)
            UserDefaults.standard.removeObject(forKey: Self.savedCueKey)
        }
    }
    /// Earlier versions kept one repeating reminder; it becomes the saved time.
    private func adoptRepeatingReminder() async {
        guard scheduled == nil else { return }
        // Convert non-Sendable SDK objects inside their callback. Only value
        // types cross into the main actor.
        let value: ReminderTime? = await withCheckedContinuation { continuation in
            UNUserNotificationCenter.current().getPendingNotificationRequests { requests in
                let match = requests.first { $0.identifier == ReminderTime.requestID }
                if let trigger = match?.trigger as? UNCalendarNotificationTrigger,
                   let hour = trigger.dateComponents.hour, let minute = trigger.dateComponents.minute {
                    continuation.resume(returning: ReminderTime(hour: hour, minute: minute))
                } else {
                    continuation.resume(returning: nil)
                }
            }
        }
        guard let value, scheduled == nil else { return }
        save(value, cue: UserDefaults.standard.string(forKey: "reminder.cue") ?? "")
    }

    /// Renew the rolling plan serially. Never record success until iOS has
    /// accepted the complete replacement, and retry when pending requests drift.
    func renew(doneToday: Bool, quietUntil: Date? = nil) async {
        saveQuiet(until: quietUntil)
        // A completion during a settings edit is applied immediately after it.
        if busy { pendingRenewal = (doneToday, quietUntil); return }
        pendingRenewal = nil
        busy = true
        defer { finishOperation() }
        await adoptRepeatingReminder()
        guard let time = scheduled else { return }
        let center = UNUserNotificationCenter.current()
        let status = await authorizationStatus(center)
        guard !Task.isCancelled else { return }
        guard status != UNAuthorizationStatus.denied.rawValue,
              status != UNAuthorizationStatus.notDetermined.rawValue else {
            needsSettings = status == UNAuthorizationStatus.denied.rawValue
            if needsSettings { message = String(localized: "Notifications are off. You can enable them in Settings.") }
            return
        }
        needsSettings = false
        let cue = UserDefaults.standard.string(forKey: Self.savedCueKey) ?? ""
        let dates = Self.dates(at: time, doneToday: doneToday, quietUntil: quietUntil)
        let signature = Self.signature(dates, cue: cue)
        if doneToday {
            // Silence only the completed journey day, even if the replacement
            // is rejected. Keep later requests in the previously valid bank.
            let cutoff = quietUntil ?? Calendar.current.dateInterval(of: .day, for: .now)?.end ?? .now
            let due = await dueIDs(center, before: cutoff)
            center.removePendingNotificationRequests(withIdentifiers: Array(due) + ReminderBank.allCases.map(\.snoozeID) + [ReminderTime.requestID, "\(ReminderTime.requestID).later"])
            center.removeDeliveredNotifications(withIdentifiers: ReminderBank.ownedIDs)
        }
        let pending = await pendingIDs(center)
        if let active = Self.activePlan(), lastPlan == signature,
           pending.intersection(ReminderBank.ownedIDs).subtracting(ReminderBank.allCases.map(\.snoozeID)) == Set(active.bank.dailyIDs) {
            return
        }
        do {
            try await replacePlan(center, dates: dates, cue: cue, time: time, explicit: false)
            message = nil
        } catch {
            lastPlan = nil
            if !Task.isCancelled { message = String(localized: "The reminder could not be saved. Please try again.") }
        }
    }

    /// Whether notifications are off, for the settings page.
    func refresh() async {
        guard !busy else { return }
        let status = await authorizationStatus(UNUserNotificationCenter.current())
        guard !Task.isCancelled, !busy else { return }
        needsSettings = status == UNAuthorizationStatus.denied.rawValue
        if needsSettings {
            message = String(localized: "Notifications are off. You can enable them in Settings.")
        } else if message == String(localized: "Notifications are off. You can enable them in Settings.") {
            message = nil
        }
    }

    /// Offer the reminder only to someone who hasn't set one or turned notifications off.
    func canOffer() async -> Bool {
        guard scheduled == nil else { return false }
        return await authorizationStatus(UNUserNotificationCenter.current()) != UNAuthorizationStatus.denied.rawValue
    }

    /// The notification text: Pip's line, with the person's own routine cue in front when set
    /// (anchor cue idea from becomio). Shared by scheduling and the settings preview.
    static func body(cue: String) -> String {
        let cue = cue.trimmingCharacters(in: .whitespacesAndNewlines).trimmingCharacters(in: CharacterSet(charactersIn: ".:"))
        return cue.isEmpty ? String(localized: "One small step, at your pace.")
            : String(localized: "\(cue). One small step, at your pace.")
    }
    static let cueLimit = 40

    private static func dates(at time: ReminderTime, doneToday: Bool, quietUntil: Date?) -> [Date] {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = .current
        return ReminderPlan.dates(at: time, now: .now, calendar: calendar, doneToday: doneToday, quietUntil: quietUntil)
    }

    private static func signature(_ dates: [Date], cue: String) -> String {
        dates.map { String($0.timeIntervalSince1970) }.joined(separator: ",") + "|" + cue
    }

    private static func requests(dates: [Date], cue: String, bank: ReminderBank, token: String) -> [UNNotificationRequest] {
        let content = UNMutableNotificationContent()
        // Exactly what the primer shows, plus a non-personal generation token.
        content.title = String(localized: "Pip is ready when you are")
        content.body = body(cue: cue)
        content.sound = .default
        content.categoryIdentifier = categoryID
        content.userInfo = [tokenKey: token]
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = .current
        return zip(bank.dailyIDs, dates).map { id, date in
            var parts = calendar.dateComponents([.year, .month, .day, .hour, .minute], from: date)
            parts.calendar = calendar
            return UNNotificationRequest(identifier: id, content: content,
                                         trigger: UNCalendarNotificationTrigger(dateMatching: parts, repeats: false))
        }
    }

    private func pendingIDs(_ center: UNUserNotificationCenter) async -> Set<String> {
        await withCheckedContinuation { continuation in
            center.getPendingNotificationRequests { requests in
                continuation.resume(returning: Set(requests.map(\.identifier)))
            }
        }
    }

    private func dueIDs(_ center: UNUserNotificationCenter, before cutoff: Date) async -> Set<String> {
        await withCheckedContinuation { continuation in
            center.getPendingNotificationRequests { requests in
                let due = requests.filter { request in
                    guard ReminderBank.ownedIDs.contains(request.identifier),
                          let date = (request.trigger as? UNCalendarNotificationTrigger)?.nextTriggerDate() else { return false }
                    return date < cutoff
                }
                continuation.resume(returning: Set(due.map(\.identifier)))
            }
        }
    }

    /// Stage into the inactive bank. An explicit update which fails leaves both
    /// the previous configuration and its pending notifications untouched.
    private func replacePlan(_ center: UNUserNotificationCenter, dates: [Date], cue: String,
                             time: ReminderTime, explicit: Bool) async throws {
        let bank = Self.activePlan()?.bank.other ?? .a
        let token = UUID().uuidString
        let requests = Self.requests(dates: dates, cue: cue, bank: bank, token: token)
        guard requests.count == ReminderPlan.days else { throw JourneyError.invalidState }
        // Only the daily ones: an "In an hour" may still be waiting in this bank.
        center.removePendingNotificationRequests(withIdentifiers: bank.dailyIDs)
        do {
            for request in requests {
                try Task.checkCancellation()
                try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<Void, any Error>) in
                    center.add(request) { error in
                        if let error { continuation.resume(throwing: error) }
                        else { continuation.resume(returning: ()) }
                    }
                }
            }
            try Task.checkCancellation()
        } catch {
            center.removePendingNotificationRequests(withIdentifiers: bank.dailyIDs)
            throw error
        }
        // The previous bank is only removed once the full new plan was accepted.
        save(time, cue: cue)
        UserDefaults.standard.set(["bank": bank.rawValue, "token": token], forKey: Self.activeKey)
        lastPlan = Self.signature(dates, cue: cue)
        center.removePendingNotificationRequests(withIdentifiers: bank.retiredIDs(keepingSnooze: !explicit))
        if explicit { center.removeDeliveredNotifications(withIdentifiers: ReminderBank.ownedIDs) }
    }

    func schedule(hour: Int, minute: Int, cue: String = "", doneToday: Bool, quietUntil: Date? = nil) async {
        guard !busy, let time = ReminderTime(hour: hour, minute: minute) else { return }
        busy = true
        defer { finishOperation() }
        message = nil
        needsSettings = false
        saveQuiet(until: quietUntil)
        let center = UNUserNotificationCenter.current()
        do {
            let status = await authorizationStatus(center)
            if status == UNAuthorizationStatus.notDetermined.rawValue {
                let granted: Bool = try await withCheckedThrowingContinuation { continuation in
                    center.requestAuthorization(options: [.alert, .sound]) { granted, error in
                        if let error { continuation.resume(throwing: error) }
                        else { continuation.resume(returning: granted) }
                    }
                }
                guard granted else {
                    needsSettings = true
                    message = String(localized: "Notifications are off. You can enable them in Settings.")
                    return
                }
            } else if status == UNAuthorizationStatus.denied.rawValue {
                needsSettings = true
                message = String(localized: "Notifications are off. You can enable them in Settings.")
                return
            }
            let effective = pendingRenewal ?? (done: doneToday, quietUntil: quietUntil)
            let dates = Self.dates(at: time, doneToday: effective.done, quietUntil: effective.quietUntil)
            try await replacePlan(center, dates: dates, cue: cue, time: time, explicit: true)
        } catch {
            message = String(localized: "The reminder could not be saved. Please try again.")
        }
    }

    private func authorizationStatus(_ center: UNUserNotificationCenter) async -> Int {
        await withCheckedContinuation { continuation in
            center.getNotificationSettings { settings in
                continuation.resume(returning: settings.authorizationStatus.rawValue)
            }
        }
    }

    func disable() {
        guard !busy else { return }
        let center = UNUserNotificationCenter.current()
        center.removePendingNotificationRequests(withIdentifiers: ReminderBank.ownedIDs)
        center.removeDeliveredNotifications(withIdentifiers: ReminderBank.ownedIDs)
        lastPlan = nil
        save(nil, cue: "")
        UserDefaults.standard.removeObject(forKey: Self.activeKey)
        UserDefaults.standard.removeObject(forKey: Self.quietKey)
        pendingRenewal = nil
        needsSettings = false
        message = nil
    }
}

/// Answers the reminder: a tap or "Open my step" opens the step page, "In an hour" asks once more.
/// It never starts or finishes a step.
final class ReminderResponder: NSObject, UNUserNotificationCenterDelegate {
    private let open: @MainActor @Sendable () -> Void
    init(open: @escaping @MainActor @Sendable () -> Void) {
        self.open = open
        super.init()
        let center = UNUserNotificationCenter.current()
        center.delegate = self
        let openAction = UNNotificationAction(identifier: ReminderManager.openAction, title: String(localized: "Open my step"), options: .foreground)
        center.setNotificationCategories([
            UNNotificationCategory(identifier: ReminderManager.categoryID, actions: [
                openAction,
                UNNotificationAction(identifier: ReminderManager.laterAction, title: String(localized: "In an hour")),
            ], intentIdentifiers: []),
            UNNotificationCategory(identifier: ReminderManager.snoozeCategoryID, actions: [openAction], intentIdentifiers: [])
        ])
    }

    nonisolated func userNotificationCenter(_ center: UNUserNotificationCenter, didReceive response: UNNotificationResponse) async {
        switch response.actionIdentifier {
        case ReminderManager.laterAction:
            let request = response.notification.request
            guard let active = ReminderManager.activePlan(),
                  active.bank.dailyIDs.contains(request.identifier),
                  request.content.userInfo[ReminderManager.tokenKey] as? String == active.token,
                  Date.now.timeIntervalSince(response.notification.date) < 24 * 3600,
                  UserDefaults.standard.object(forKey: ReminderManager.timeKey) != nil,
                  (UserDefaults.standard.object(forKey: ReminderManager.quietKey) as? Date ?? .distantPast) <= .now,
                  let content = request.content.mutableCopy() as? UNMutableNotificationContent else { return }
            content.categoryIdentifier = ReminderManager.snoozeCategoryID
            let snooze = UNNotificationRequest(identifier: active.bank.snoozeID, content: content,
                                               trigger: UNTimeIntervalNotificationTrigger(timeInterval: 3600, repeats: false))
            await withCheckedContinuation { (continuation: CheckedContinuation<Void, Never>) in
                center.add(snooze) { _ in continuation.resume() }
            }
            // A change or completion may have happened whilst iOS accepted it.
            if ReminderManager.activePlan()?.token != active.token ||
                (UserDefaults.standard.object(forKey: ReminderManager.quietKey) as? Date ?? .distantPast) > .now {
                center.removePendingNotificationRequests(withIdentifiers: [active.bank.snoozeID])
            }
        case ReminderManager.openAction, UNNotificationDefaultActionIdentifier:
            await open()
        default: break
        }
    }
}

/// Board 51, once, after the very first step: a time in one tap. iOS asks for permission only
/// after someone picks a time here.
struct ReminderOffer: View {
    let model: AppModel
    let path: Path
    /// The content's height, so the sheet fits it.
    let onHeight: (CGFloat) -> Void
    private enum Choice: Hashable { case morning, lunch, evening, other }
    @State private var choice = Choice.evening
    @State private var other = ReminderOffer.time(19, 0)
    @AppStorage("reminder.cue") private var cue = ""
    @Environment(\.dismiss) private var dismiss
    @Environment(\.openURL) private var openURL
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(ToastCenter.self) private var toasts

    private static func time(_ hour: Int, _ minute: Int) -> Date {
        Calendar.current.date(bySettingHour: hour, minute: minute, second: 0, of: .now) ?? .now
    }
    private var picked: Date {
        switch choice {
        case .morning: Self.time(9, 0)
        case .lunch: Self.time(12, 30)
        case .evening: Self.time(19, 0)
        case .other: other
        }
    }
    private func text(_ date: Date) -> String { date.formatted(date: .omitted, time: .shortened) }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: Space.section) {
                VStack(alignment: .leading, spacing: Space.beside) {
                    PipView(size: PipSize.medium, mood: .welcoming)
                    VStack(alignment: .leading, spacing: Space.close) {
                        Text("When should Pip knock?").typography(.display).accessibilityAddTraits(.isHeader)
                        Text("Once a day, and only on days you haven't done your step.")
                            .typography(.body).foregroundStyle(Palette.inkSecondary)
                    }
                    .fixedSize(horizontal: false, vertical: true)
                }
                VStack(spacing: Space.beside) {
                    let columns = Array(repeating: GridItem(.flexible(), spacing: Space.beside),
                                        count: dynamicTypeSize.isAccessibilitySize ? 1 : 2)
                    LazyVGrid(columns: columns, spacing: Space.beside) {
                        option("Morning", .morning, Self.time(9, 0))
                        option("Lunch", .lunch, Self.time(12, 30))
                        option("Evening", .evening, Self.time(19, 0))
                        option("Other", .other, nil)
                    }
                    if choice == .other {
                        DatePicker("Time", selection: $other, displayedComponents: .hourAndMinute)
                            .typography(.label)
                            .frame(minHeight: Metrics.minTapTarget)
                            .transition(.opacity)
                    }
                }
                .haptic(.choose, trigger: choice)
                VStack(spacing: Space.close) {
                    if let message = model.reminders.message {
                        Text(message).typography(.caption).foregroundStyle(Palette.inkSecondary)
                    }
                    if model.reminders.needsSettings {
                        Button("Open Settings") {
                            if let url = URL(string: UIApplication.openSettingsURLString) { openURL(url) }
                        }
                        .buttonStyle(PrimaryFillStyle(path: path))
                    } else {
                        Button("Remind me at \(text(picked))") { remind() }
                            .buttonStyle(PrimaryFillStyle(path: path))
                            .disabled(model.reminders.busy)
                    }
                    Button("Not now") { dismiss() }
                        .typography(.button).foregroundStyle(Palette.inkSecondary)
                        .frame(maxWidth: .infinity, minHeight: Metrics.minTapTarget)
                }
            }
            .padding(.horizontal, Inset.page)
            .padding(.top, Space.section)
            .padding(.bottom, Space.beside)
            .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { onHeight($0) }
        }
        .scrollBounceBehavior(.basedOnSize)
        .foregroundStyle(Palette.ink)
        .background(Palette.card.ignoresSafeArea())
        .floatingSheetStyle()
        .presentationDragIndicator(.visible)
    }

    private func option(_ title: LocalizedStringKey, _ value: Choice, _ date: Date?) -> some View {
        let on = choice == value
        return Button {
            withAnimation(Motion.change(reduceMotion)) { choice = value }
        } label: {
            HStack(spacing: Space.close) {
                Text(title).typography(.label).foregroundStyle(Palette.ink)
                Spacer(minLength: 0)
                if let date {
                    Text(text(date)).typography(.label)
                        .foregroundStyle(on ? Palette.action(for: path) : Palette.inkSecondary)
                } else {
                    Image(systemName: "chevron.right").font(.footnote.weight(.bold))
                        .foregroundStyle(on ? Palette.action(for: path) : Palette.inkSecondary)
                        .accessibilityHidden(true)
                }
            }
            .lineLimit(1).minimumScaleFactor(0.8)
            .padding(.horizontal, Inset.button)
            .frame(maxWidth: .infinity, minHeight: Metrics.primaryHeight)
            .choiceSurface(on, path: path)
        }
        .buttonStyle(PressableButtonStyle())
        .accessibilityAddTraits(on ? .isSelected : [])
    }

    private func remind() {
        let parts = Calendar.current.dateComponents([.hour, .minute], from: picked)
        guard let hour = parts.hour, let minute = parts.minute else { return }
        let time = text(picked)
        Task {
            await model.reminders.schedule(hour: hour, minute: minute, cue: cue, doneToday: model.doneToday, quietUntil: model.reminderQuietUntil)
            guard model.reminders.message == nil, model.reminders.scheduled != nil else { return }
            toasts.show(String(localized: "Reminder set for \(time)"))
            dismiss()
        }
    }
}

struct ReminderSettingsView: View {
    let manager: ReminderManager
    let model: AppModel
    @State private var time = Calendar.current.date(bySettingHour: 19, minute: 0, second: 0, of: .now) ?? .now
    /// An optional routine to tie the reminder to ("After my first coffee"). Only on this iPhone.
    @AppStorage("reminder.cue") private var cue = ""
    @Environment(\.scenePhase) private var phase
    @Environment(\.openURL) private var openURL
    @Environment(ToastCenter.self) private var toasts
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    private var path: Path {
        if case .ready(let profile) = model.launch { return profile.selectedPath }
        return .social
    }

    var body: some View {
        Form {
            if manager.scheduled == nil {
                Section {
                    ReminderPrimer(message: ReminderManager.body(cue: cue))
                        .listRowInsets(EdgeInsets())
                        .listRowBackground(Color.clear)
                }
            }
            Section("Daily reminder") {
                Text("Pip stays quiet on days you've done your step. After two weeks away, reminders stop until you open BoldShift again.")
                    .typography(.body)
                DatePicker("Time", selection: $time, displayedComponents: .hourAndMinute)
                VStack(alignment: .leading, spacing: Space.tight) {
                    Text("Tie it to a routine · Optional").typography(.label)
                    TextField("After my first coffee", text: $cue)
                        .typography(.body)
                        .textInputAutocapitalization(.sentences)
                        .submitLabel(.done)
                        .onChange(of: cue) { _, new in
                            if new.count > ReminderManager.cueLimit { cue = String(new.prefix(ReminderManager.cueLimit)) }
                        }
                        .frame(minHeight: Metrics.minTapTarget)
                    Text("Something you already do each day. Your words appear in the reminder, on your Lock Screen.")
                        .typography(.caption).foregroundStyle(Palette.inkSecondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
                .padding(.vertical, Space.tight)
                VStack(alignment: .leading, spacing: Space.tight) {
                    Text("Your reminder").typography(.caption).textCase(.uppercase).foregroundStyle(Palette.inkSecondary)
                    Text("Pip is ready when you are").typography(.label)
                    Text(ReminderManager.body(cue: cue)).typography(.caption).foregroundStyle(Palette.inkSecondary)
                }
                .accessibilityElement(children: .combine)
                if dynamicTypeSize.isAccessibilitySize {
                    saveButton.listRowSeparator(.hidden)
                }
                if manager.scheduled != nil {
                    Button("Turn off reminder", role: .destructive) { manager.disable() }
                        .typography(.label)
                        .foregroundStyle(Palette.destructive)
                        .disabled(manager.busy || model.busy)
                        .frame(minHeight: Metrics.minTapTarget)
                }
                if dynamicTypeSize.isAccessibilitySize { problem }
            }
        }
        // Pinned, so it's never behind the tab bar. What went wrong shows right above it. At
        // accessibility sizes both stay in the page, or they'd fill the screen.
        .safeAreaInset(edge: .bottom, spacing: 0) {
            if !dynamicTypeSize.isAccessibilitySize {
                VStack(alignment: .leading, spacing: Space.close) {
                    problem
                    saveButton
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.horizontal, Inset.page)
                .padding(.vertical, Space.beside)
                .background(Palette.ground.ignoresSafeArea(edges: .bottom))
            }
        }
        .navigationTitle("Reminders")
        .brandPage()
        .task(id: phase) {
            guard phase == .active, !model.busy else { return }
            await manager.refresh()
            if let scheduled = manager.scheduled,
               let date = Calendar.current.date(bySettingHour: scheduled.hour, minute: scheduled.minute, second: 0, of: .now) {
                time = date
            }
        }
    }

    private var saveButton: some View {
        Button(manager.scheduled == nil ? "Turn on reminder" : "Update reminder") {
            let parts = Calendar.current.dateComponents([.hour, .minute], from: time)
            if let hour = parts.hour, let minute = parts.minute {
                Task {
                    await manager.schedule(hour: hour, minute: minute, cue: cue, doneToday: model.doneToday, quietUntil: model.reminderQuietUntil)
                    if manager.scheduled != nil && manager.message == nil {
                        toasts.show(String(localized: "Reminder set for \(time.formatted(date: .omitted, time: .shortened))"))
                    }
                }
            }
        }
        .buttonStyle(PrimaryFillStyle(path: path))
        .disabled(manager.busy || model.busy)
    }

    @ViewBuilder private var problem: some View {
        if let message = manager.message {
            Text(message).typography(.caption)
            if manager.needsSettings {
                Button("Open Settings") {
                    if let url = URL(string: UIApplication.openSettingsURLString) { openURL(url) }
                }.frame(minHeight: Metrics.minTapTarget)
            }
        }
    }
}

/// Notification priming (adapted from CompactNotificationView): three of Pip's reminders drop
/// in once, so people see what they're agreeing to before iOS asks. Static under Reduce Motion.
private struct ReminderPrimer: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var shown = 0
    /// The front card (last) is the real reminder, word for word; the cards behind show no text.
    /// Reminders never carry progress ("Camp 1 is close"), so the preview doesn't either.
    /// The reminder's body, cue included, so the preview always matches what will arrive.
    var message = ReminderManager.body(cue: "")
    private var lines: [(String, String)] {
        Array(repeating: (String(localized: "Pip is ready when you are"), message), count: 3)
    }

    var body: some View {
        VStack(spacing: Space.close) {
            ZStack(alignment: .top) {
                ForEach(lines.indices, id: \.self) { index in
                    previewCard(index)
                }
            }
            .frame(minHeight: 100, alignment: .top)
            // The cards behind peek out below the front one; keep the caption clear of them.
            .padding(.bottom, Space.peer)
            Text("One gentle nudge a day, at the time you choose.")
                .typography(.caption).foregroundStyle(Palette.inkSecondary)
                .multilineTextAlignment(.center)
        }
        .padding(.vertical, Space.close)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Example reminder: Pip is ready when you are. \(message)")
        .task {
            guard !reduceMotion else { shown = lines.count; return }
            for index in 1...lines.count {
                do { try await Task.sleep(for: .seconds(index == 1 ? 0.3 : 0.7)) } catch { return }
                withAnimation(Motion.celebrate) { shown = index }
            }
        }
    }

    private func previewCard(_ index: Int) -> some View {
        let line = lines[index]
        let depth = CGFloat(max(0, shown - 1 - index))
        let scale: CGFloat = 1 - depth * 0.05
        let opacity: Double = index < shown ? 1 - Double(depth) * 0.25 : 0
        let entry: CGFloat = index < shown ? 0 : -40
        return notification(line.0, line.1, behind: depth > 0)
            .scaleEffect(scale, anchor: .bottom)
            .offset(y: depth * 10 + entry)
            .opacity(opacity)
            .zIndex(Double(index))
    }

    private func notification(_ title: String, _ body: String, behind: Bool) -> some View {
        HStack(spacing: Space.beside) {
            PipView(size: PipSize.mini, idle: false)
                .background(Palette.goldTint, in: RoundedRectangle(cornerRadius: Metrics.iconTileRadius))
            VStack(alignment: .leading, spacing: Space.tight) {
                HStack {
                    Text("BoldShift").typography(.caption).foregroundStyle(Palette.inkSecondary)
                    Spacer()
                    Text("now").typography(.caption).foregroundStyle(Palette.inkSecondary)
                }
                Text(title).typography(.label)
                // Two lines, like a real notification, so a routine cue isn't cut off.
                Text(body).typography(.caption).foregroundStyle(Palette.inkSecondary)
                    .lineLimit(2).fixedSize(horizontal: false, vertical: true)
            }
        }
        // Cards behind the front one are plain, so no text peeks out under it.
        .opacity(behind ? 0 : 1)
        .padding(Inset.row)
        .background(Palette.card, in: RoundedRectangle(cornerRadius: Metrics.chipCardRadius + 4))
        .elevation(.raised)
    }
}
