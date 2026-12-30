import Foundation

/// View-local lifecycle for asynchronous work. Reserve before spawning a task;
/// cancellation invalidates its identity before any late result can arrive.
public struct InteractionRequest: Equatable, Sendable {
    public private(set) var current: UUID?
    public var isActive: Bool { current != nil }
    public init() {}
    @discardableResult public mutating func begin() -> UUID {
        let token = UUID()
        current = token
        return token
    }
    public func accepts(_ token: UUID) -> Bool { current == token }
    @discardableResult public mutating func finish(_ token: UUID) -> Bool {
        guard accepts(token) else { return false }
        current = nil
        return true
    }
    public mutating func cancel() { current = nil }
}
