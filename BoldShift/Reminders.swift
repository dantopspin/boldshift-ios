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
            content.title = "BoldShift"
            content.body = "A moment for practice, if it suits you."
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
                .disabled(manager.busy || model.busy)
                .frame(minHeight: Metrics.minTapTarget)
                if manager.scheduled != nil {
                    Button("Turn off reminder", role: .destructive) { manager.disable() }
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
