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
        let center = UNUserNotificationCenter.current()
        let requests = await center.pendingNotificationRequests()
        guard !busy else { return }
        let match = requests.first { $0.identifier == ReminderTime.requestID }
        if let trigger = match?.trigger as? UNCalendarNotificationTrigger,
           let hour = trigger.dateComponents.hour, let minute = trigger.dateComponents.minute {
            scheduled = ReminderTime(hour: hour, minute: minute)
        } else { scheduled = nil }
    }

    func schedule(hour: Int, minute: Int) async {
        guard !busy, let time = ReminderTime(hour: hour, minute: minute) else { return }
        busy = true
        defer { busy = false }
        message = nil
        let center = UNUserNotificationCenter.current()
        do {
            let settings = await center.notificationSettings()
            if settings.authorizationStatus == .notDetermined {
                guard try await center.requestAuthorization(options: [.alert, .sound]) else {
                    message = "Notifications are off. You can enable them in Settings."
                    return
                }
            } else if settings.authorizationStatus == .denied {
                message = "Notifications are off. You can enable them in Settings."
                return
            }
            let content = UNMutableNotificationContent()
            content.title = "BoldShift"
            content.body = "A moment for practice, if it suits you."
            content.sound = .default
            // No profile, journal, path or streak information in a notification.
            // One stable identifier replaces a prior pending reminder.
            let components = DateComponents(hour: time.hour, minute: time.minute)
            let trigger = UNCalendarNotificationTrigger(dateMatching: components, repeats: true)
            try await center.add(UNNotificationRequest(identifier: ReminderTime.requestID, content: content, trigger: trigger))
            scheduled = time
        } catch {
            message = "The reminder could not be saved. Your previous reminder has not been intentionally removed."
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
    @State private var manager = ReminderManager()
    @State private var time = Calendar.current.date(bySettingHour: 19, minute: 0, second: 0, of: .now) ?? .now
    @Environment(\.scenePhase) private var phase
    @Environment(\.openURL) private var openURL

    var body: some View {
        Form {
            Section("Daily reminder") {
                Text("Choose a time that suits you. Reminders use your device's local time and are optional.")
                    .typography(.body)
                DatePicker("Time", selection: $time, displayedComponents: .hourAndMinute)
                Button(manager.scheduled == nil ? "Enable reminder" : "Update reminder") {
                    let parts = Calendar.current.dateComponents([.hour, .minute], from: time)
                    if let hour = parts.hour, let minute = parts.minute {
                        Task { await manager.schedule(hour: hour, minute: minute) }
                    }
                }
                .disabled(manager.busy)
                .frame(minHeight: Metrics.minTapTarget)
                if manager.scheduled != nil {
                    Button("Turn off reminder", role: .destructive) { manager.disable() }
                        .disabled(manager.busy)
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
        .task(id: phase) {
            guard phase == .active else { return }
            await manager.refresh()
            if let scheduled = manager.scheduled,
               let date = Calendar.current.date(bySettingHour: scheduled.hour, minute: scheduled.minute, second: 0, of: .now) {
                time = date
            }
        }
    }
}
