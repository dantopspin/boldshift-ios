import ActivityKit
import Foundation

/// Shared, deliberately minimal read-only system surface. No journal, recording,
/// rating, preference or profile snapshot crosses into the extension.
struct StepActivityAttributes: ActivityAttributes, Sendable {
    struct ContentState: Codable, Hashable, Sendable {
        let title: String
        /// Optional so an activity started by an earlier version still reads.
        var step: Int?
        let expiresAt: Date
    }
    let key: String
}

enum StepSurface {
    static let climbURL = URL(string: "boldshift://climb")!
    static let stepURL = URL(string: "boldshift://step")!
    /// Opens the finishing page. It saves nothing: the person confirms there.
    static func finishURL(for key: String) -> URL {
        var components = URLComponents(url: URL(string: "boldshift://finish")!, resolvingAgainstBaseURL: false)!
        components.queryItems = [URLQueryItem(name: "attempt", value: key)]
        return components.url ?? stepURL
    }
}
