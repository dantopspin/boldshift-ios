import SwiftUI
import UIKit
import Observation
import UserNotifications

@MainActor @Observable
final class ReminderManager {
    private(set) var scheduled: ReminderTime?
    private(set) var busy = false
    private(set) var message: String?

    func refresh() async {
        guard !busy else { return }
        busy = true
        defer { busy = false }
        let center = UNUserNotificationCenter.current()
        // Convert non-Sendable SDK objects inside their callback. Only value
        // types cross into the main actor.
        let value: ReminderTime? = await withCheckedContinuation { continuation in
            center.getPendingNotificationRequests { requests in
                let match = requests.first { $0.identifier == ReminderTime.requestID }
                if let trigger = match?.trigger as? UNCalendarNotificationTrigger,
                   let hour = trigger.dateComponents.hour, let minute = trigger.dateComponents.minute {
                    continuation.resume(returning: ReminderTime(hour: hour, minute: minute))
                } else {
                    continuation.resume(returning: nil)
                }
            }
        }
        guard !Task.isCancelled else { return }
        scheduled = value
        let status = await authorizationStatus(center)
        guard !Task.isCancelled else { return }
        if status == UNAuthorizationStatus.denied.rawValue {
            message = String(localized: "Notifications are off. You can enable them in Settings.")
        } else { message = nil }
    }

    func schedule(hour: Int, minute: Int) async {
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
            let content = UNMutableNotificationContent()
            // Exactly what the primer shows: Pip's voice, nothing personal.
            content.title = String(localized: "Pip is ready when you are")
            content.body = String(localized: "One small step, at your pace.")
            content.sound = .default
            // No profile, journal, path or streak information in a notification.
            // One stable identifier replaces a prior pending reminder.
            let components = DateComponents(hour: time.hour, minute: time.minute)
            let trigger = UNCalendarNotificationTrigger(dateMatching: components, repeats: true)
            try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<Void, any Error>) in
                center.add(UNNotificationRequest(identifier: ReminderTime.requestID, content: content, trigger: trigger)) { error in
                    if let error { continuation.resume(throwing: error) }
                    else { continuation.resume(returning: ()) }
                }
            }
            scheduled = time
        } catch {
            message = String(localized: "The reminder could not be saved. Your previous reminder has not been intentionally removed.")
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
        center.removePendingNotificationRequests(withIdentifiers: [ReminderTime.requestID])
        center.removeDeliveredNotifications(withIdentifiers: [ReminderTime.requestID])
        scheduled = nil
        message = nil
    }
}

struct ReminderSettingsView: View {
    let manager: ReminderManager
    let model: AppModel
    @State private var time = Calendar.current.date(bySettingHour: 19, minute: 0, second: 0, of: .now) ?? .now
    @Environment(\.scenePhase) private var phase
    @Environment(\.openURL) private var openURL
    @Environment(ToastCenter.self) private var toasts
    private var path: Path {
        if case .ready(let profile) = model.launch { return profile.selectedPath }
        return .social
    }

    var body: some View {
        Form {
            if manager.scheduled == nil {
                Section {
                    ReminderPrimer()
                        .listRowInsets(EdgeInsets())
                        .listRowBackground(Color.clear)
                }
            }
            Section("Daily reminder") {
                Text("Choose a time that suits you. Reminders use your device's local time and are optional.")
                    .typography(.body)
                DatePicker("Time", selection: $time, displayedComponents: .hourAndMinute)
                Button(manager.scheduled == nil ? "Turn on reminder" : "Update reminder") {
                    let parts = Calendar.current.dateComponents([.hour, .minute], from: time)
                    if let hour = parts.hour, let minute = parts.minute {
                        Task {
                            await manager.schedule(hour: hour, minute: minute)
                            if manager.scheduled != nil && manager.message == nil {
                                toasts.show(String(localized: "Reminder set for \(time.formatted(date: .omitted, time: .shortened))"))
                            }
                        }
                    }
                }
                .buttonStyle(PrimaryFillStyle(path: path))
                .disabled(manager.busy || model.busy)
                .listRowSeparator(.hidden)
                if manager.scheduled != nil {
                    Button("Turn off reminder", role: .destructive) { manager.disable() }
                        .typography(.label)
                        .foregroundStyle(Palette.destructive)
                        .disabled(manager.busy || model.busy)
                        .frame(minHeight: Metrics.minTapTarget)
                }
                if let message = manager.message {
                    Text(message).typography(.caption)
                    Button("Open Settings") {
                        if let url = URL(string: UIApplication.openSettingsURLString) { openURL(url) }
                    }.frame(minHeight: Metrics.minTapTarget)
                }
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
}


/// Notification priming (adapted from CompactNotificationView): three of Pip's reminders drop
/// in once, so people see what they're agreeing to before iOS asks. Static under Reduce Motion.
private struct ReminderPrimer: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var shown = 0
    /// The front card (last) is the real reminder, word for word; the cards behind show no text.
    /// Reminders never carry progress ("Camp 1 is close"), so the preview doesn't either.
    private let lines: [(String, String)] = [
        (String(localized: "Pip is ready when you are"), String(localized: "One small step, at your pace.")),
        (String(localized: "Pip is ready when you are"), String(localized: "One small step, at your pace.")),
        (String(localized: "Pip is ready when you are"), String(localized: "One small step, at your pace.")),
    ]

    var body: some View {
        VStack(spacing: Metrics.small) {
            ZStack(alignment: .top) {
                ForEach(Array(lines.enumerated()), id: \.offset) { index, line in
                    let depth = CGFloat(max(0, shown - 1 - index))
                    notification(line.0, line.1, behind: depth > 0)
                        .scaleEffect(1 - depth * 0.05, anchor: .bottom)
                        .offset(y: depth * 10)
                        .opacity(index < shown ? 1 - depth * 0.25 : 0)
                        .offset(y: index < shown ? 0 : -40)
                        .zIndex(Double(index))
                }
            }
            .frame(height: 100, alignment: .top)
            Text("A gentle nudge at the time you choose. Never more than one a day.")
                .typography(.caption).foregroundStyle(Palette.inkSecondary)
                .multilineTextAlignment(.center)
        }
        .padding(.vertical, Metrics.small)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Example reminder: Pip is ready when you are. One small step, at your pace.")
        .task {
            guard !reduceMotion else { shown = lines.count; return }
            for index in 1...lines.count {
                do { try await Task.sleep(for: .seconds(index == 1 ? 0.3 : 0.7)) } catch { return }
                withAnimation(Motion.celebrate) { shown = index }
            }
        }
    }

    private func notification(_ title: String, _ body: String, behind: Bool) -> some View {
        HStack(spacing: Metrics.medium) {
            PipView(size: 40, glow: false, idle: false)
                .background(Palette.goldTint, in: RoundedRectangle(cornerRadius: Metrics.iconTileRadius))
            VStack(alignment: .leading, spacing: 1) {
                HStack {
                    Text("BoldShift").typography(.caption).foregroundStyle(Palette.inkSecondary)
                    Spacer()
                    Text("now").typography(.caption).foregroundStyle(Palette.inkSecondary)
                }
                Text(title).typography(.label)
                Text(body).typography(.caption).foregroundStyle(Palette.inkSecondary)
            }
        }
        // Cards behind the front one are plain, so no text peeks out under it.
        .opacity(behind ? 0 : 1)
        .padding(Metrics.medium)
        .background(Palette.card, in: RoundedRectangle(cornerRadius: Metrics.chipCardRadius + 4))
        .shadow(color: Palette.ink.opacity(0.08), radius: 10, y: 6)
    }
}
