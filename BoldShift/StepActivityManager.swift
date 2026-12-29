import ActivityKit
import Foundation
import Observation

@MainActor @Observable
final class StepActivityManager {
    private(set) var activeKey: String?
    private(set) var busy = false

    func reconcile(keeping key: String?) async {
        let activities = Activity<StepActivityAttributes>.activities
        for activity in activities {
            if activity.attributes.key != key || activity.content.state.expiresAt <= .now {
                await activity.end(nil, dismissalPolicy: .immediate)
            }
        }
        activeKey = Activity<StepActivityAttributes>.activities.first {
            $0.attributes.key == key && $0.content.state.expiresAt > .now &&
            $0.activityState == .active
        }?.attributes.key
    }

    /// Removal is independent of start state. A stale Remove button can never create a cue.
    func remove() async {
        guard !busy else { return }
        busy = true
        defer { busy = false }
        await reconcile(keeping: nil)
    }

    /// Only called by an explicit button. A live activity is a cue, never a writer.
    func enable(key: String, title: String, step: Int, expiresAt: Date) async throws {
        guard !busy, !Task.isCancelled, !PrivacyLock.persistedEnabled, expiresAt > .now else { throw JourneyError.unavailable }
        busy = true
        defer { busy = false }
        await reconcile(keeping: key)
        if activeKey == key { return }
        guard ActivityAuthorizationInfo().areActivitiesEnabled, !PrivacyLock.persistedEnabled,
              !Task.isCancelled, expiresAt > .now else { throw JourneyError.unavailable }
        let state = StepActivityAttributes.ContentState(title: title, step: step, expiresAt: expiresAt)
        _ = try Activity<StepActivityAttributes>.request(attributes: StepActivityAttributes(key: key),
                                 content: ActivityContent(state: state, staleDate: expiresAt), pushType: nil)
        activeKey = key
    }
}
