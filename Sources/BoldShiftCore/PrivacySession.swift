import Foundation

/// Local authentication is an injected result. Stale callbacks cannot unlock a
/// backgrounded session or change the stored preference.
public struct PrivacySession: Equatable, Sendable {
    public enum Intent: Equatable, Sendable { case enable, disable, unlock }
    public enum Phase: Equatable, Sendable {
        case locked, unlocked, authenticating(Intent, UUID)
    }
    public private(set) var enabled: Bool
    public private(set) var phase: Phase

    public init(enabled: Bool) {
        self.enabled = enabled
        phase = enabled ? .locked : .unlocked
    }

    public var allowsContent: Bool {
        if !enabled { return true }
        switch phase {
        case .unlocked, .authenticating(.disable, _): return true
        default: return false
        }
    }

    public mutating func begin(_ intent: Intent) -> UUID? {
        switch (intent, enabled, phase) {
        case (.enable, false, .unlocked), (.disable, true, .unlocked), (.unlock, true, .locked):
            let token = UUID()
            phase = .authenticating(intent, token)
            return token
        default: return nil
        }
    }

    @discardableResult
    public mutating func resolve(token: UUID, success: Bool) -> Bool {
        guard case .authenticating(let intent, let expected) = phase, expected == token else { return false }
        if success {
            switch intent {
            case .enable: enabled = true
            case .disable: enabled = false
            case .unlock: break
            }
        }
        phase = intent == .unlock && !success ? .locked : .unlocked
        return true
    }

    public mutating func background() {
        phase = enabled ? .locked : .unlocked
    }
}
