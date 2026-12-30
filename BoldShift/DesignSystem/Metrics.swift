import SwiftUI
enum Metrics {
    /// How far scrolled content takes to fade out under the clock.
    static let topFade: CGFloat = 32
    /// The person's picture on You, on the page that changes it, and as saved.
    static let avatar: CGFloat = 84
    static let avatarLarge: CGFloat = 104
    static let avatarPixels: CGFloat = 640
    static let cardRadius: CGFloat = 24
    static let buttonRadius: CGFloat = 15
    static let minTapTarget: CGFloat = 44
    static let iconTile: CGFloat = 36
    static let iconTileRadius: CGFloat = 12
    static let rowHeight: CGFloat = 60
    static let optionRadius: CGFloat = 14
    static let chipCardRadius: CGFloat = 16
    static let labelRadius: CGFloat = 8
    static let bubbleRadius: CGFloat = 18
    static let bubbleTailRadius: CGFloat = 6
    static let buttonLip: CGFloat = 4
    static let trayRadius: CGFloat = 36
    static let primaryHeight: CGFloat = 52
    static let brandGlyph: CGFloat = 32
    static let climbPicture: CGFloat = 36
    static let posterWidth: CGFloat = 360
    static let posterHeight: CGFloat = 640
    static let posterPip: CGFloat = 272
    /// From Pip's feet to the words, down the snow.
    static let posterGap: CGFloat = 48
    static let posterPreviewHeight: CGFloat = 420
    static let stepMark: CGFloat = 30
    static let pressedScale: CGFloat = 0.97
    // A subtle non-motion press state that retains AA contrast on brand surfaces.
    static let pressedOpacity: Double = 0.95
    static let slideKnob: CGFloat = 56
    static let slideCommitFraction: CGFloat = 0.85
    static let toastDismissDistance: CGFloat = 24
    static let toastFlickDistance: CGFloat = 56
    static let toastDragStart: CGFloat = 12
    static let slideTrackInset: CGFloat = 6
    /// The button held to light a spark: taller, it's the page's one job.
    static let holdHeight: CGFloat = 60
    static let recordMark: CGFloat = 12
}

/// Gaps between things, in multiples of 4. Pick by what the two things are to
/// each other, not by eye: the closer the relationship, the smaller the gap.
/// The gap around a group is always larger than any gap inside it.
enum Space {
    /// One thought: a title and the line that explains it.
    static let tight: CGFloat = 4
    /// Parts of one control: chip next to chip, an icon and its label.
    static let close: CGFloat = 8
    /// Belongs to: a number beside its tip, a heading above its list, options of one question.
    static let beside: CGFloat = 12
    /// Same kind, next one: tip after tip, card after card.
    static let peer: CGFloat = 20
    /// New subject.
    static let section: CGFloat = 32
    /// New moment: around a celebration or a welcome.
    static let hero: CGFloat = 48
}

/// Padding inside things, from an edge to its content.
enum Inset {
    static let page: CGFloat = 20
    static let card: CGFloat = 20
    static let button: CGFloat = 16
    static let chip: CGFloat = 12
    static let row: CGFloat = 12
}

/// Pip's five sizes, by the job it has on the page. The world scene and the poster scale their own.
enum PipSize {
    /// Beside a tip or a notice.
    static let mini: CGFloat = 40
    /// Beside a card's title.
    static let small: CGFloat = 56
    /// Leading a prompt or a tray.
    static let medium: CGFloat = 96
    /// Leading a page.
    static let large: CGFloat = 144
    /// The moment itself: something was finished.
    static let hero: CGFloat = 208
}

/// Outline widths.
enum Stroke {
    /// A quiet edge around content you don't choose.
    static let hairline: CGFloat = 1
    /// A choice that isn't chosen, and tinted cards.
    static let outline: CGFloat = 1.5
    /// The chosen one, and the empty ring before a tick.
    static let selected: CGFloat = 2
}
