import Foundation

/// Product IDs are proposed for App Store Connect setup. Only verified StoreKit
/// transactions for these IDs may be converted to an access grant.
public enum ProProduct: String, CaseIterable, Sendable {
    case monthly = "com.dantopspin.boldshift.pro.monthly"
    case lifetime = "com.dantopspin.boldshift.pro.lifetime"
}
public struct ProGrant: Equatable, Sendable {
    public let product: ProProduct
    public let expiration: Date?
    public let revoked: Bool
    public let upgraded: Bool
    public let gracePeriodExpiration: Date?
    public init(product: ProProduct, expiration: Date?, revoked: Bool = false, upgraded: Bool = false, gracePeriodExpiration: Date? = nil) {
        self.product = product
        self.expiration = expiration
        self.revoked = revoked
        self.upgraded = upgraded
        self.gracePeriodExpiration = gracePeriodExpiration
    }
    public func allowsAccess(at date: Date) -> Bool {
        guard !revoked, !upgraded else { return false }
        switch product {
        case .monthly:
            guard let expiration else { return false }
            return expiration > date || (gracePeriodExpiration.map { $0 > date } ?? false)
        case .lifetime: return expiration == nil && gracePeriodExpiration == nil
        }
    }
}

public struct ReminderTime: Equatable, Sendable {
    public let hour: Int
    public let minute: Int
    public init?(hour: Int, minute: Int) {
        guard (0...23).contains(hour), (0...59).contains(minute) else { return nil }
        self.hour = hour
        self.minute = minute
    }
    public static let requestID = "boldshift.daily.practice"
}
