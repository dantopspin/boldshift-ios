import SwiftUI
import UIKit
import Observation
import UserNotifications

/// What a reminder needs to know about the journey, taken when it's planned.
struct ReminderState: Equatable {
    var doneToday = false
    var quietUntil: Date?
    /// Off with app lock on, or when they turned names off.
    var allowsName = false
    var step: NamedStep?
    var timezoneID = TimeZone.current.identifier

    var name: NamedStep? { allowsName ? step : nil }
}

/// The daily reminder. The chosen time lives in UserDefaults; what iOS holds is one-off
/// reminders for the next two weeks (`ReminderPlan`), renewed whenever the app opens or a
/// step is done. That keeps it quiet on days already done, and after two weeks away it stops.
@MainActor @Observable
final class ReminderManager {
    private(set) var scheduled: ReminderTime? = ReminderManager.saved
    private(set) var busy = false
    private(set) var message: String?
    @ObservationIgnored private var lastPlan: String?
    @ObservationIgnored private var pendingRenewal: ReminderState?
    private(set) var needsSettings = false
    /// Whether a reminder may say which step is next. The day after a step, once.
    var namesStep = UserDefaults.standard.object(forKey: ReminderManager.namesStepKey) as? Bool ?? true {
        didSet { UserDefaults.standard.set(namesStep, forKey: Self.namesStepKey) }
    }

    nonisolated static let timeKey = "reminder.time", savedCueKey = "reminder.savedCue", offeredKey = "reminder.offered"
    nonisolated static let namesStepKey = "reminder.namesStep", namedIDKey = "reminder.namedID"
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
                await renew(pending)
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
            UNUserNotificationCenter.current().getPendingNotificationRequests { @Sendable requests in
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
    func renew(_ state: ReminderState) async {
        saveQuiet(until: state.quietUntil)
        // A completion during a settings edit is applied immediately after it.
        if busy { pendingRenewal = state; return }
        pendingRenewal = nil
        busy = true
        defer { finishOperation() }
        await adoptRepeatingReminder()
        guard let time = scheduled else { return }
        let center = UNUserNotificationCenter.current()
        if !state.allowsName { hideName(center) }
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
        let dates = Self.dates(at: time, doneToday: state.doneToday, quietUntil: state.quietUntil)
        let signature = Self.signature(dates, cue: cue, state: state)
        if state.doneToday {
            // Silence only the completed journey day, even if the replacement
            // is rejected. Keep later requests in the previously valid bank.
            let cutoff = state.quietUntil ?? Calendar.current.dateInterval(of: .day, for: .now)?.end ?? .now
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
            try await replacePlan(center, dates: dates, cue: cue, state: state, time: time, explicit: false)
            message = nil
        } catch {
            lastPlan = nil
            if !Task.isCancelled { message = String(localized: "The reminder could not be saved. Please try again.") }
        }
    }

    /// Names were turned off or app lock went on: what already says a step goes at once, even if
    /// iOS then refuses the new plan.
    private func hideName(_ center: UNUserNotificationCenter) {
        guard let id = UserDefaults.standard.string(forKey: Self.namedIDKey) else { return }
        center.removePendingNotificationRequests(withIdentifiers: [id] + ReminderBank.allCases.map(\.snoozeID))
        center.removeDeliveredNotifications(withIdentifiers: ReminderBank.ownedIDs)
        UserDefaults.standard.removeObject(forKey: Self.namedIDKey)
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

    static func title(_ step: NamedStep?) -> String {
        guard let step else { return String(localized: "Pip is ready when you are") }
        return step.picked ? String(localized: "The one you picked") : String(localized: "Pip picked one for you")
    }

    /// Their own routine text, then the step by name or one of four generic lines, which rotate by local day.
    static func body(cue: String, step: NamedStep?, tone: ReminderPlan.Tone = .smallStep) -> String {
        let cue = String(cue.prefix(cueLimit)).trimmingCharacters(in: .whitespacesAndNewlines)
            .trimmingCharacters(in: CharacterSet(charactersIn: ".:"))
        let line: String = if let step {
            String(localized: "Today: \(step.title.prefix(1).lowercased() + step.title.dropFirst()).")
        } else { switch tone {
        case .smallStep: String(localized: "One small step, at your pace.")
        case .privatePractice: String(localized: "A private rehearsal is always an option.")
        case .welcome: String(localized: "However today goes, a small step counts.")
        case .ownPace: String(localized: "Take a moment for yourself, if now is a good time.")
        } }
        return cue.isEmpty ? line : String(localized: "\(cue). \(line)")
    }
    static let cueLimit = 40

    private static func dates(at time: ReminderTime, doneToday: Bool, quietUntil: Date?) -> [Date] {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = .current
        return ReminderPlan.dates(at: time, now: .now, calendar: calendar, doneToday: doneToday, quietUntil: quietUntil)
    }

    private static func signature(_ dates: [Date], cue: String, state: ReminderState) -> String {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = .current
        return dates.map { "\($0.timeIntervalSince1970):\(ReminderPlan.tone(for: $0, calendar: calendar).rawValue)" }
            .joined(separator: ",") + "|\(cue)|\(state.name.map { "\($0)" } ?? "")"
    }

    private static func requests(dates: [Date], cue: String, named: (index: Int, step: NamedStep)?, bank: ReminderBank, token: String) -> [UNNotificationRequest] {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = .current
        return zip(bank.dailyIDs, dates).enumerated().map { index, item in
            let (id, date) = item
            let step = named?.index == index ? named?.step : nil
            let content = UNMutableNotificationContent()
            content.title = title(step)
            content.body = body(cue: cue, step: step, tone: ReminderPlan.tone(for: date, calendar: calendar))
            content.sound = .default
            content.categoryIdentifier = categoryID
            content.userInfo = [tokenKey: token]
            var parts = calendar.dateComponents([.year, .month, .day, .hour, .minute], from: date)
            parts.calendar = calendar
            return UNNotificationRequest(identifier: id, content: content,
                                         trigger: UNCalendarNotificationTrigger(dateMatching: parts, repeats: false))
        }
    }

    private func pendingIDs(_ center: UNUserNotificationCenter) async -> Set<String> {
        await withCheckedContinuation { continuation in
            center.getPendingNotificationRequests { @Sendable requests in
                continuation.resume(returning: Set(requests.map(\.identifier)))
            }
        }
    }

    private func dueIDs(_ center: UNUserNotificationCenter, before cutoff: Date) async -> Set<String> {
        await withCheckedContinuation { continuation in
            center.getPendingNotificationRequests { @Sendable requests in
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
                             state: ReminderState, time: ReminderTime, explicit: Bool) async throws {
        let bank = Self.activePlan()?.bank.other ?? .a
        let token = UUID().uuidString
        let named = state.name.flatMap { step in
            step.index(in: dates, timezoneID: state.timezoneID).map { (index: $0, step: step) }
        }
        let requests = Self.requests(dates: dates, cue: cue, named: named, bank: bank, token: token)
        guard requests.count == ReminderPlan.days else { throw JourneyError.invalidState }
        // Only the daily ones: an "In an hour" may still be waiting in this bank.
        center.removePendingNotificationRequests(withIdentifiers: bank.dailyIDs)
        do {
            for request in requests {
                try Task.checkCancellation()
                try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<Void, any Error>) in
                    center.add(request) { @Sendable error in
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
        if let named { UserDefaults.standard.set(bank.dailyIDs[named.index], forKey: Self.namedIDKey) }
        lastPlan = Self.signature(dates, cue: cue, state: state)
        center.removePendingNotificationRequests(withIdentifiers: bank.retiredIDs(keepingSnooze: !explicit))
        if explicit { center.removeDeliveredNotifications(withIdentifiers: ReminderBank.ownedIDs) }
    }

    func schedule(hour: Int, minute: Int, cue: String = "", state: ReminderState) async {
        guard !busy, let time = ReminderTime(hour: hour, minute: minute) else { return }
        busy = true
        defer { finishOperation() }
        message = nil
        needsSettings = false
        saveQuiet(until: state.quietUntil)
        let center = UNUserNotificationCenter.current()
        do {
            let status = await authorizationStatus(center)
            if status == UNAuthorizationStatus.notDetermined.rawValue {
                let granted: Bool = try await withCheckedThrowingContinuation { continuation in
                    center.requestAuthorization(options: [.alert, .sound]) { @Sendable granted, error in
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
            let effective = pendingRenewal ?? state
            let dates = Self.dates(at: time, doneToday: effective.doneToday, quietUntil: effective.quietUntil)
            try await replacePlan(center, dates: dates, cue: cue, state: effective, time: time, explicit: true)
        } catch {
            message = String(localized: "The reminder could not be saved. Please try again.")
        }
    }

    /// iOS answers these on a background queue. Every callback in this file says `@Sendable`, so
    /// no compiler version can tie it to the main actor, which would stop the app.
    private func authorizationStatus(_ center: UNUserNotificationCenter) async -> Int {
        await withCheckedContinuation { continuation in
            center.getNotificationSettings { @Sendable settings in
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
        UserDefaults.standard.removeObject(forKey: Self.namedIDKey)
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
                center.add(snooze) { @Sendable _ in continuation.resume() }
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
    @State private var choice = Choice.morning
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
                        Text("When should I remind you?").typography(.display).accessibilityAddTraits(.isHeader)
                        Text("Once a day, and never after your step is done.")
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
                ReminderPreview(cue: cue, step: model.reminderState.name, time: text(picked))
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
                        .foregroundStyle(on ? Palette.accent(for: path) : Palette.inkSecondary)
                } else {
                    Image(systemName: "chevron.right").font(.footnote.weight(.bold))
                        .foregroundStyle(on ? Palette.accent(for: path) : Palette.inkSecondary)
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
            await model.reminders.schedule(hour: hour, minute: minute, cue: cue, state: model.reminderState)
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
    @Environment(PrivacyLock.self) private var privacy
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    private var path: Path {
        if case .ready(let profile) = model.launch { return profile.selectedPath }
        return .social
    }

    var body: some View {
        Form {
            Group {
                Section {
                    ReminderPreview(cue: cue, step: model.reminderState.name, time: time.formatted(date: .omitted, time: .shortened))
                        .listRowInsets(EdgeInsets())
                        .listRowBackground(Color.clear)
                }
                Section("Daily reminder") {
                    Text("Pip changes the wording, not the time you choose. Reminders stay quiet on days you've done your step and stop after two weeks away.")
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
                        Text("Something you already do each day. Your words appear on your Lock Screen, so avoid private details.")
                            .typography(.caption).foregroundStyle(Palette.inkSecondary)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    .padding(.vertical, Space.tight)
                    VStack(alignment: .leading, spacing: Space.tight) {
                        Toggle("Name my step", isOn: Binding(get: { manager.namesStep && !privacy.enabled }, set: { manager.namesStep = $0 }))
                            .typography(.label)
                            .tint(Palette.action(for: path))
                            .disabled(privacy.enabled)
                            .frame(minHeight: Metrics.minTapTarget)
                            .accessibilityIdentifier("reminder.namesStep")
                        Text(privacy.enabled ? "App lock is on, so Pip never names your step."
                             : "Only on the day after a step. Your iPhone's notification settings decide if the words show while it's locked.")
                            .typography(.caption).foregroundStyle(Palette.inkSecondary)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    .padding(.vertical, Space.tight)
                    if dynamicTypeSize.isAccessibilitySize {
                        saveButton.listRowSeparator(.hidden)
                    }
                    if manager.scheduled != nil {
                        Button("Turn off reminder", role: .destructive) { manager.disable() }
                            .typography(.label)
                            .foregroundStyle(Palette.destructiveText)
                            .disabled(manager.busy || model.busy)
                            .frame(minHeight: Metrics.minTapTarget)
                    }
                    if dynamicTypeSize.isAccessibilitySize { problem }
                }
            }
            .listRowBackground(Palette.card)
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
                    await manager.schedule(hour: hour, minute: minute, cue: cue, state: model.reminderState)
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

/// The next reminder with its real words, so what will be on the Lock Screen is seen before iOS asks.
private struct ReminderPreview: View {
    let cue: String
    let step: NamedStep?
    let time: String

    var body: some View {
        VStack(alignment: .leading, spacing: Space.close) {
            // The list row clips at its edge, so the words line up with the card's text instead.
            Eyebrow("How it looks").padding(.leading, Inset.row)
            HStack(spacing: Space.beside) {
                PipView(size: PipSize.mini, idle: false)
                    .background(Palette.goldTint, in: RoundedRectangle(cornerRadius: Metrics.iconTileRadius))
                    .accessibilityHidden(true)
                VStack(alignment: .leading, spacing: Space.tight) {
                    HStack(alignment: .firstTextBaseline) {
                        Text(ReminderManager.title(step)).typography(.label)
                        Spacer(minLength: Space.close)
                        Text(time).typography(.caption).foregroundStyle(Palette.inkSecondary)
                    }
                    Text(ReminderManager.body(cue: cue, step: step)).typography(.caption).foregroundStyle(Palette.inkSecondary)
                }
                .fixedSize(horizontal: false, vertical: true)
            }
            .padding(Inset.row)
            .frame(maxWidth: .infinity, alignment: .leading)
            .cardSurface()
            .accessibilityElement(children: .combine)
            .accessibilityIdentifier("reminder.preview")
        }
    }
}
