import SwiftUI
/// Semantic fallback for the development build. Bundle licensed Bricolage/Nunito fonts before release.
enum Typography {
    static let display: Font = .largeTitle.weight(.heavy)
    static let title: Font = .title2.weight(.heavy)
    static let cardTitle: Font = .headline.weight(.bold)
    static let body: Font = .body.weight(.medium)
    static let button: Font = .body.weight(.bold)
    static let caption: Font = .caption.weight(.semibold)
}
