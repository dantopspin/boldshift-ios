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
    static let card = color(0xFFFFFF)
    static let cardMuted = color(0xEEF2F8)
    static let hairline = color(0xDCE3EE)
    static let disabledMark = color(0xA9B6C8)
    static let onAction = color(0xFFFFFF)
    static let gold = color(0xF5A623)
    static let onGold = color(0x2A1A00)
    static let goldText = color(0x8A5A00)
    static let goldTint = color(0xFFF4DE)
    static let emberText = color(0xB93A20)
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

    static func action(for path: Path) -> Color {
        switch path {
        case .social: color(0x0A66CC)
        case .speaking: color(0xB4530C)
        case .assertiveness: color(0x7A28C9)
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
