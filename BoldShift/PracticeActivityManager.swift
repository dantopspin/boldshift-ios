import ActivityKit
import SwiftUI
import Observation

@MainActor @Observable
final class PracticeActivityManager {
    private struct Identity: Equatable {
        let path: Path
        let attempt: Attempt
    }
    @ObservationIgnored private var identity: Identity?
    private(set) var active = false
    private(set) var busy = false
    private(set) var error: String?
    @ObservationIgnored private var deadline: Date?
    @ObservationIgnored private var stopRequested = false

    /// User-initiated, local only. Never put the step text or the user's
    /// rehearsal response on a potentially public Lock Screen.
    func start(path: Path, attempt: Attempt, timezoneID: String, now: Date) async {
        guard !busy else { return }
        busy = true
        stopRequested = false
        defer { busy = false }
        error = nil
        guard ActivityAuthorizationInfo().areActivitiesEnabled else {
            error = String(localized: "Live Activities are unavailable. You can enable them in Settings.")
            return
        }
        guard let zone = TimeZone(identifier: timezoneID) else { return }
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = zone
        guard let midnight = calendar.dateInterval(of: .day, for: now)?.end else { return }
        let expires = min(midnight, now.addingTimeInterval(3600))
        guard expires > now else { return }
        for old in Activity<PracticeActivityAttributes>.activities {
            await old.end(nil, dismissalPolicy: .immediate)
        }
        active = false
        identity = nil
        deadline = nil
        guard !Task.isCancelled, !stopRequested else { return }
        do {
            _ = try Activity.request(attributes: PracticeActivityAttributes(id: UUID()),
                content: ActivityContent(state: .init(expiresAt: expires), staleDate: expires),
                pushType: nil)
            identity = Identity(path: path, attempt: attempt)
            deadline = expires
            active = true
        } catch {
            error = String(localized: "The Live Activity couldn't start. Your step is still saved.")
        }
    }

    /// Keep only a currently valid in-process attempt. On relaunch, there is
    /// no identity to match, so end any orphaned generic activities.
    func reconcile(path: Path?, attempt: Attempt?, today: Int?, entitled: Bool, now: Date = .now) async {
        guard !busy else { return }
        if let identity, let deadline, let path, let attempt,
           identity == Identity(path: path, attempt: attempt),
           today == attempt.dayOrdinal, entitled, now < deadline,
           Activity<PracticeActivityAttributes>.activities.contains(where: { $0.activityState == .active }) {
            active = true
        } else {
            await stop()
        }
    }

    func stop() async {
        stopRequested = true
        guard !busy else { return }
        busy = true
        defer { busy = false }
        for activity in Activity<PracticeActivityAttributes>.activities {
            await activity.end(nil, dismissalPolicy: .immediate)
        }
        active = false
        identity = nil
        deadline = nil
    }
}

/// User sees exactly what the OS surface contains before opting in.
struct PracticeActivityControl: View {
    let model: AppModel
    let challenge: Challenge
    @Environment(PrivacyLock.self) private var privacy
    var body: some View {
        if !privacy.enabled {
            VStack(alignment: .leading, spacing: Metrics.small) {
                Text("Keep a quiet reminder on your Lock Screen or Dynamic Island. It shows only BoldShift, never your step or notes.")
                    .typography(.caption).foregroundStyle(Palette.inkSecondary)
                Button(model.livePractice.active ? "Stop Live Activity" : "Keep practice in view") {
                    Task {
                        if model.livePractice.active { await model.livePractice.stop() }
                        else { await model.startPracticeActivity(challenge, privacy: privacy) }
                    }
                }
                .buttonStyle(SecondaryFillStyle())
                .disabled(model.busy || model.livePractice.busy)
                if let error = model.livePractice.error {
                    Text(error).typography(.caption).foregroundStyle(Palette.inkSecondary)
                }
                Text("The reminder expires after at most an hour. iOS may keep it visible until you reopen BoldShift or dismiss it.")
                    .typography(.caption).foregroundStyle(Palette.inkSecondary)
            }
        }
    }
}
