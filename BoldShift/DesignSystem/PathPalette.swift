import SwiftUI

/// Colours that depend on the path. Apart from `Palette` because the widget extension
/// shares those colours but doesn't know about paths.
extension Palette {
    /// The fill of a primary button, under `onAction`. For words, icons and lines use `accent`.
    static func action(for path: Path) -> Color {
        switch path {
        case .social: color(0x0A66CC, night: 0x1B6FD6)
        case .speaking: color(0xB4530C, night: 0xB9560E)
        case .assertiveness: color(0x7A28C9, night: 0x9045DB)
        }
    }
    /// Words, icons and lines in the path colour, on the page or a card.
    static func accent(for path: Path) -> Color {
        switch path {
        case .social: color(0x0A66CC, night: 0x78B8FF)
        case .speaking: color(0xB4530C, night: 0xFFA869)
        case .assertiveness: color(0x7A28C9, night: 0xD0A6FF)
        }
    }
    /// The darker lip under primary buttons.
    static func actionDeep(for path: Path) -> Color {
        switch path {
        case .social: color(0x084F9E, night: 0x0F4C99)
        case .speaking: color(0x8A3F08, night: 0x7E3A08)
        case .assertiveness: color(0x5C1E99, night: 0x5F2A96)
        }
    }
    static func fill(for path: Path) -> Color {
        switch path {
        case .social: color(0x1A8CFF, night: 0x3B9BFF)
        case .speaking: color(0xFA7918, night: 0xFF8A3D)
        case .assertiveness: color(0x9B49E8, night: 0xAE68F0)
        }
    }
    /// The groove of a control in the path colour, such as the slider. Text on it is `onTrack`.
    static func track(for path: Path) -> Color {
        switch path {
        case .social: color(0xCFE3FB, night: 0x24446B)
        case .speaking: color(0xFCDDC4, night: 0x563720)
        case .assertiveness: color(0xE4D3F8, night: 0x48306A)
        }
    }
    static func onTrack(for path: Path) -> Color {
        switch path {
        case .social: color(0x084F9E, night: 0xB5D7FF)
        case .speaking: color(0x8A3F08, night: 0xFFCFAE)
        case .assertiveness: color(0x5C1E99, night: 0xE6D0FF)
        }
    }
    static func tint(for path: Path) -> Color {
        switch path {
        case .social: color(0xEAF4FF, night: 0x1E3A5C)
        case .speaking: color(0xFFF1E6, night: 0x4A3021)
        case .assertiveness: color(0xF5EEFD, night: 0x3E2A55)
        }
    }
}
