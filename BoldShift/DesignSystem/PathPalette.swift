import SwiftUI

/// Colours that depend on the path. Apart from `Palette` because the widget extension
/// shares those colours but doesn't know about paths.
extension Palette {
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
    /// The groove of a control in the path colour, such as the slider. Text on it is `actionDeep`.
    static func track(for path: Path) -> Color {
        switch path {
        case .social: color(0xCFE3FB)
        case .speaking: color(0xFCDDC4)
        case .assertiveness: color(0xE4D3F8)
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
