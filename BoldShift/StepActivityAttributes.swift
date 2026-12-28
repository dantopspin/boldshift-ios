import ActivityKit
import Foundation
import SwiftUI

/// Shared, deliberately minimal read-only system surface. No journal, recording,
/// rating, preference or profile snapshot crosses into the extension.
struct StepActivityAttributes: ActivityAttributes, Sendable {
    struct ContentState: Codable, Hashable, Sendable {
        let title: String
        let expiresAt: Date
    }
    let key: String
}

enum StepSurface {
    static let climbURL = URL(string: "boldshift://climb")
    // Same flame gold as the app palette; this extension cannot import the
    // app-only Path and UI framework. See DESIGN.md's system-surface exception.
    static let flame = Color(red: 245.0 / 255, green: 166.0 / 255, blue: 35.0 / 255) // design-lint: ignore -- shared system-surface gold matches Palette.gold
}
