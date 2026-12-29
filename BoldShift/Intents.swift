import AppIntents
import Foundation

/// One navigation signal shared by app shortcuts and deep links. It never writes progress.
enum ClimbRoute {
    static let key = "navigation.climbRequest"
    @MainActor static func request() {
        UserDefaults.standard.set(UUID().uuidString, forKey: key)
    }
}

/// Siri, Shortcuts and Spotlight open the protected Climb tab.
struct OpenTodayIntent: AppIntent {
    static let title: LocalizedStringResource = "Open today's step"
    static let description = IntentDescription("Opens BoldShift on today's step.")
    static let openAppWhenRun = true

    @MainActor func perform() async throws -> some IntentResult {
        ClimbRoute.request()
        return .result()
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
