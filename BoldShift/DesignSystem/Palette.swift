import SwiftUI

enum Palette {
    static func color(_ value: UInt32) -> Color {
        Color(red: Double((value >> 16) & 255) / 255,
              green: Double((value >> 8) & 255) / 255,
              blue: Double(value & 255) / 255)
    }
    static let ink = color(0x14161C)
    static let inkSecondary = color(0x4E5A6B)
    static let ground = color(0xEEF4FC)
    /// UIKit scene shield shares the ground token.
    @MainActor static var privacyShield: UIColor { UIColor(ground) }
    static let card = color(0xFFFFFF)
    static let cardMuted = color(0xEEF2F8)
    static let hairline = color(0xDCE3EE)
    static let disabledMark = color(0xA9B6C8)
    static let onAction = color(0xFFFFFF)
    static let gold = color(0xF5A623)
    static let onGold = color(0x2A1A00)
    static let goldText = color(0x8A5A00)
    static let goldTint = color(0xFFF4DE)
    static let goldLine = color(0xF5D28F)
    static let sunrise = color(0xFFE9C7)
    static let emberText = color(0xB93A20)
    /// Destructive actions only (erase data).
    static let destructive = color(0xC8321E)
    static let skyTop = color(0xE3EEFC)
    static let skyBottom = color(0xF5F9FE)
    static let sun = color(0xFFE7B3)
    static let ridgeFar = color(0xE6EDF8)
    static let ridgeNear = color(0xD2DFF0)
    static let slope = color(0xC9D8EC)
    static let roadCurb = color(0xAEBFD8)
    static let pipLight = color(0xFFE7A8)
    static let pipMid = color(0xF8B23A)
    static let pipShade = color(0xE8890C)
    static let pipHighlight = color(0xFFF4D2)
    static let pipBlush = color(0xE9963A)
    static let pipGlow = color(0xFFC453)
    // Trail scene (mockup 1)
    static let ridgeMid = color(0xDCE6F4)
    static let roadMid = color(0xFAFCFF)
    static let roadFar = color(0xEDF2F9)
    static let trailPost = color(0xB89B72)
    static let stopSide = color(0xC9D4E3)
    static let tentSide = color(0xE3C27A)
    static let tentLine = color(0xB87A10)
    static let ember = color(0xFB5436)
    static let platformSide = color(0xC27F0E)
    static let platformShadow = color(0x784600)
    // Altitude (path idea 3)
    static let hillFar = color(0xE2ECEF)
    static let hillMid = color(0xD3E4DA)
    static let hillNear = color(0xC2DBC5)
    static let hillSlope = color(0xB1D0B3)
    static let hillBush = color(0x9FC79F)
    static let forestFar = color(0xDCE7EF)
    static let forestMid = color(0xC9DBD3)
    static let forestNear = color(0xB0CCBB)
    static let forestSlope = color(0x9CBFA6)
    static let pine = color(0x5E8C6C)
    static let pineLight = color(0x78A584)
    static let lake = color(0xB9D6EE)
    static let snowFar = color(0xF1F4F9)
    static let snowMid = color(0xE6ECF4)
    static let snowNear = color(0xDDE4EE)
    static let snowSlope = color(0xD2DBE8)
    static let pipLimb = color(0xE08A0E)
    static let pipBelly = color(0xFFE29A)
    static let pipCheek = color(0xFF8A65)
    /// Resting Pip, dimmed until tomorrow.
    static let track = color(0xE6ECF4)
    static let journal = color(0xFFFBF2)
    static let journalLine = color(0xF3E3C3)
    static let pipDimLight = color(0xF4E6C6)
    static let pipDimMid = color(0xDDBF84)
    static let pipDimShade = color(0xC49A55)

    static func action(for path: Path) -> Color {
        switch path {
        case .social: color(0x0A66CC)
        case .speaking: color(0xB4530C)
        case .assertiveness: color(0x7A28C9)
        }
    }
    /// The darker lip under primary buttons.
    static func actionDeep(for path: Path) -> Color {
        switch path {
        case .social: color(0x084F9E)
        case .speaking: color(0x8A3F08)
        case .assertiveness: color(0x5C1E99)
        }
    }
    static func fill(for path: Path) -> Color {
        switch path {
        case .social: color(0x1A8CFF)
        case .speaking: color(0xFA7918)
        case .assertiveness: color(0x9B49E8)
        }
    }
    static func tint(for path: Path) -> Color {
        switch path {
        case .social: color(0xEAF4FF)
        case .speaking: color(0xFFF1E6)
        case .assertiveness: color(0xF5EEFD)
        }
    }
}
