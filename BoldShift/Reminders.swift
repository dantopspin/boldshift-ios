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
    /// What was last handed to iOS, so opening the app doesn't write the same plan again.
    @ObservationIgnored private var lastPlan: String?

    nonisolated static let timeKey = "reminder.time", savedCueKey = "reminder.savedCue", offeredKey = "reminder.offered"
    nonisolated static let categoryID = "boldshift.daily", openAction = "open", laterAction = "later"
    nonisolated static let snoozeID = "\(ReminderTime.requestID).later"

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
    private static func requestID(_ index: Int) -> String { "\(ReminderTime.requestID).\(index)" }
    private static var requestIDs: [String] {
        [ReminderTime.requestID, snoozeID] + (0..<ReminderPlan.days).map(requestID)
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
        guard let value, scheduled == nil, !busy else { return }
        save(value, cue: UserDefaults.standard.string(forKey: "reminder.cue") ?? "")
    }

    /// On every app open and after a step: renews the next two weeks, without today once it's done.
    func renew(doneToday: Bool) async {
        await adoptRepeatingReminder()
        guard !busy, let time = scheduled else { return }
        let cue = UserDefaults.standard.string(forKey: Self.savedCueKey) ?? ""
        let requests = Self.requests(at: time, cue: cue, doneToday: doneToday)
        let plan = requests.compactMap { ($0.trigger as? UNCalendarNotificationTrigger)?.dateComponents.description }.joined() + cue
        guard plan != lastPlan else { return }
        lastPlan = plan
        let center = UNUserNotificationCenter.current()
        center.removePendingNotificationRequests(withIdentifiers: doneToday
            ? [ReminderTime.requestID, Self.snoozeID] : [ReminderTime.requestID])
        if doneToday { center.removeDeliveredNotifications(withIdentifiers: Self.requestIDs) }
        for request in requests { center.add(request, withCompletionHandler: nil) }
    }

    /// Whether notifications are off, for the settings page.
    func refresh() async {
        guard !busy else { return }
        let status = await authorizationStatus(UNUserNotificationCenter.current())
        guard !Task.isCancelled, !busy else { return }
        message = status == UNAuthorizationStatus.denied.rawValue
            ? String(localized: "Notifications are off. You can enable them in Settings.") : nil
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

    private static func requests(at time: ReminderTime, cue: String, doneToday: Bool) -> [UNNotificationRequest] {
        let content = UNMutableNotificationContent()
        // Exactly what the primer shows: Pip's voice, nothing personal.
        content.title = String(localized: "Pip is ready when you are")
        content.body = body(cue: cue)
        content.sound = .default
        content.categoryIdentifier = categoryID
        // No profile, journal, path or progress in a notification. The optional cue is the
        // person's own words, shown because they chose to add it.
        let calendar = Calendar.current
        return ReminderPlan.dates(at: time, now: .now, calendar: calendar, doneToday: doneToday).enumerated().map { index, date in
            let parts = calendar.dateComponents([.year, .month, .day, .hour, .minute], from: date)
            return UNNotificationRequest(identifier: requestID(index), content: content,
                                         trigger: UNCalendarNotificationTrigger(dateMatching: parts, repeats: false))
        }
    }

    func schedule(hour: Int, minute: Int, cue: String = "", doneToday: Bool) async {
        guard !busy, let time = ReminderTime(hour: hour, minute: minute) else { return }
        busy = true
        defer { busy = false }
        message = nil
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
                    message = String(localized: "Notifications are off. You can enable them in Settings.")
                    return
                }
            } else if status == UNAuthorizationStatus.denied.rawValue {
                message = String(localized: "Notifications are off. You can enable them in Settings.")
                return
            }
            // Stable identifiers replace whatever was pending before.
            for request in Self.requests(at: time, cue: cue, doneToday: doneToday) {
                try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<Void, any Error>) in
                    center.add(request) { error in
                        if let error { continuation.resume(throwing: error) }
                        else { continuation.resume(returning: ()) }
                    }
                }
            }
            center.removePendingNotificationRequests(withIdentifiers: [ReminderTime.requestID, Self.snoozeID])
            lastPlan = nil
            save(time, cue: cue)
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
        center.removePendingNotificationRequests(withIdentifiers: Self.requestIDs)
        center.removeDeliveredNotifications(withIdentifiers: Self.requestIDs)
        lastPlan = nil
        save(nil, cue: "")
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
        center.setNotificationCategories([UNNotificationCategory(identifier: ReminderManager.categoryID, actions: [
            UNNotificationAction(identifier: ReminderManager.openAction, title: String(localized: "Open my step"), options: .foreground),
            UNNotificationAction(identifier: ReminderManager.laterAction, title: String(localized: "In an hour")),
        ], intentIdentifiers: [])])
    }

    nonisolated func userNotificationCenter(_ center: UNUserNotificationCenter, didReceive response: UNNotificationResponse,
                                            withCompletionHandler completionHandler: @escaping () -> Void) {
        switch response.actionIdentifier {
        case ReminderManager.laterAction:
            center.add(UNNotificationRequest(identifier: ReminderManager.snoozeID, content: response.notification.request.content,
                                             trigger: UNTimeIntervalNotificationTrigger(timeInterval: 3600, repeats: false)), withCompletionHandler: nil)
        case ReminderManager.openAction, UNNotificationDefaultActionIdentifier:
            let open = open
            Task { @MainActor in open() }
        default: break
        }
        completionHandler()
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
            await model.reminders.schedule(hour: hour, minute: minute, cue: cue, doneToday: model.doneToday)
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
                    await manager.schedule(hour: hour, minute: minute, cue: cue, doneToday: model.doneToday)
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
            Button("Open Settings") {
                if let url = URL(string: UIApplication.openSettingsURLString) { openURL(url) }
            }.frame(minHeight: Metrics.minTapTarget)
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
            PipView(size: PipSize.mini, glow: false, idle: false)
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
