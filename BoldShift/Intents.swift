import AppIntents

/// Siri, Shortcuts and Spotlight (adapted from OrderLatte). On iOS 18–25 a plain intent opens
/// BoldShift on today's step; interactive snippets wait for iOS 26 and the widget work.
struct OpenTodayIntent: AppIntent {
    static let title: LocalizedStringResource = "Open today's step"
    static let description = IntentDescription("Opens BoldShift on today's step.")
    static let openAppWhenRun = true

    @MainActor func perform() async throws -> some IntentResult {
        .result()
    }
}

struct BoldShiftShortcuts: AppShortcutsProvider {
    static var appShortcuts: [AppShortcut] {
        AppShortcut(intent: OpenTodayIntent(),
                    phrases: ["What's my \(.applicationName) step",
                              "Open today's step in \(.applicationName)",
                              "Start my \(.applicationName) step"],
                    shortTitle: "Today's step",
                    systemImageName: "mountain.2")
    }
}
