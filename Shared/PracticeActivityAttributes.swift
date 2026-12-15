import ActivityKit
import Foundation

/// Shared with the read-only extension. No path, step ID, title, mood,
/// journal, photo, account information or entitlement leaves the app.
struct PracticeActivityAttributes: ActivityAttributes {
    struct ContentState: Codable, Hashable {
        let expiresAt: Date
    }
    let id: UUID
}
