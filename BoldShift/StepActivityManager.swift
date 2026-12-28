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

    /// Only called by an explicit button. A live activity is a cue, never a writer.
    func toggle(key: String, title: String, expiresAt: Date) async throws {
        guard !busy, !PrivacyLock.persistedEnabled, expiresAt > .now else { throw JourneyError.unavailable }
        busy = true
        defer { busy = false }
        await reconcile(keeping: key)
        if activeKey == key {
            await reconcile(keeping: nil)
            return
        }
        guard ActivityAuthorizationInfo().areActivitiesEnabled, !PrivacyLock.persistedEnabled, !Task.isCancelled else { throw JourneyError.unavailable }
        let state = StepActivityAttributes.ContentState(title: title, expiresAt: expiresAt)
        _ = try Activity<StepActivityAttributes>.request(attributes: StepActivityAttributes(key: key),
                                 content: ActivityContent(state: state, staleDate: expiresAt), pushType: nil)
        activeKey = key
    }
}
