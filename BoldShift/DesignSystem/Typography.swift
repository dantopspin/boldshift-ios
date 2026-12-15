import SwiftUI
import UIKit
import CoreText

/// Brand fonts are bundled with their unmodified upstream OFL licenses.
/// Weight and optical size use explicit variable-font axes. Dynamic Type is
/// resolved in the modifier; system fonts remain a safe fallback.
enum Typography {
    enum Role {
        case display, title, cardTitle, body, button, caption
        /// 15 pt heavy labels: tiles, chips and compact rows in the mockups.
        case label
        var size: CGFloat {
            switch self {
            case .display: 34
            case .title: 22
            case .cardTitle: 18
            case .body, .button: 17
            case .caption: 13
            case .label: 15
            }
        }
        var textStyle: Font.TextStyle {
            switch self {
            case .display: .largeTitle
            case .title: .title2
            case .cardTitle: .headline
            case .body, .button: .body
            case .caption: .caption
            case .label: .subheadline
            }
        }
        var displayFamily: Bool {
            self == .display || self == .title || self == .cardTitle
        }
        var weight: Int {
            switch self {
            case .display: 800
            case .title: 750
            case .cardTitle, .button: 700
            case .body: 500
            case .caption: 600
            case .label: 800
            }
        }
        var fallbackWeight: Font.Weight {
            switch self {
            case .display, .title: .heavy
            case .cardTitle, .button: .bold
            case .label: .heavy
            case .body: .medium
            case .caption: .semibold
            }
        }
    }

    @MainActor private static let registered: Bool = {
        for name in ["BricolageGrotesque", "NunitoSans"] {
            if let url = Bundle.main.url(forResource: name, withExtension: "ttf") {
                CTFontManagerRegisterFontsForURL(url as CFURL, .process, nil)
            }
        }
        return true
    }()

    @MainActor static func font(_ role: Role, size: CGFloat) -> Font {
        _ = registered
        let name = role.displayFamily ? "BricolageGrotesque-96ptExtraBold" : "NunitoSans-12ptExtraLight"
        guard UIFont(name: name, size: size) != nil else {
            return .system(role.textStyle).weight(role.fallbackWeight)
        }
        let base = CTFontCreateWithName(name as CFString, size, nil)
        // OpenType tags: wght, opsz. Values derived from each bundled font.
        let axes: [NSNumber: NSNumber] = [
            NSNumber(value: UInt32(0x77676874)): NSNumber(value: role.weight),
            NSNumber(value: UInt32(0x6F70737A)): NSNumber(value: role.displayFamily ? Double(min(max(role.size, 14), 96)) : 12)
        ]
        let attributes = [kCTFontVariationAttribute as String: axes] as CFDictionary
        let descriptor = CTFontDescriptorCreateWithAttributes(attributes)
        let variable = CTFontCreateCopyWithAttributes(base, size, nil, descriptor)
        return Font(variable)
    }
}

private struct BrandTypographyModifier: ViewModifier {
    let role: Typography.Role
    @ScaledMetric private var size: CGFloat

    init(role: Typography.Role) {
        self.role = role
        _size = ScaledMetric(wrappedValue: role.size, relativeTo: role.textStyle)
    }

    func body(content: Content) -> some View {
        content.font(Typography.font(role, size: size))
    }
}

extension View {
    func typography(_ role: Typography.Role) -> some View {
        modifier(BrandTypographyModifier(role: role))
    }
}
