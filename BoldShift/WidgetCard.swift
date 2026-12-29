import SwiftUI

/// What the Home Screen widget shows (board 124). Shared, so the app's question previews the real thing.
/// System type on purpose: widgets don't carry the app's fonts.
struct WidgetCard: View {
    enum State: Equatable {
        /// Nothing personal: what everyone sees until they say yes.
        case shortcut
        case waiting(sparks: Int)
        case done(sparks: Int)

        var sparks: Int? {
            switch self {
            case .shortcut: nil
            case .waiting(let sparks), .done(let sparks): sparks
            }
        }
        var isDone: Bool { if case .done = self { true } else { false } }
    }

    let state: State
    let wide: Bool
    /// One solid shape, where iOS tints the whole widget.
    var silhouette = false

    private static let smallPip: CGFloat = 76

    var body: some View {
        Group {
            if wide {
                HStack(spacing: Space.beside) {
                    pip.aspectRatio(1, contentMode: .fit).frame(maxHeight: .infinity)
                    VStack(alignment: .leading, spacing: Space.tight) {
                        title.font(.title3.weight(.heavy))
                        line.font(.subheadline)
                        count.font(.subheadline.weight(.bold))
                    }
                    Spacer(minLength: 0)
                }
            } else {
                VStack(alignment: .leading, spacing: 0) {
                    // Pip takes what the words leave.
                    pip.aspectRatio(1, contentMode: .fit).frame(maxHeight: Self.smallPip, alignment: .topLeading)
                    Spacer(minLength: Space.tight)
                    VStack(alignment: .leading, spacing: 0) {
                        title.font(.headline.weight(.heavy))
                        if state.sparks == nil { line.font(.caption) } else { count.font(.caption.weight(.bold)) }
                    }
                    .layoutPriority(1)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
        }
        .foregroundStyle(Palette.ink)
        // The widget stays light for now, like its background.
        .environment(\.colorScheme, .light)
        .minimumScaleFactor(0.7)
        .accessibilityElement(children: .combine)
    }

    static func background(_ state: State) -> LinearGradient {
        LinearGradient(colors: [state.isDone ? Palette.goldTint : Palette.skyTop, Palette.card], startPoint: .top, endPoint: .bottom)
    }

    private var pip: some View {
        PipArt(mood: state.isDone ? .resting : .happy, part: .whole, silhouette: silhouette).accessibilityHidden(true)
    }
    private var title: some View {
        Text(state == .shortcut ? "One small step" : state.isDone ? "Done for today" : "Ready when you are").lineLimit(2)
    }
    private var line: some View {
        Text(state.isDone ? "See you tomorrow" : "Open your climb").foregroundStyle(Palette.inkSecondary).lineLimit(1)
    }
    @ViewBuilder private var count: some View {
        if let sparks = state.sparks {
            HStack(spacing: Space.tight) {
                SparkleShape().frame(width: 12, height: 12).foregroundStyle(Palette.gold).accessibilityHidden(true)
                Text(sparks == 1 ? "1 spark" : "\(sparks) sparks").foregroundStyle(Palette.goldText).lineLimit(1)
            }
            .privacySensitive()
        }
    }
}

/// A four-point sparkle, the spark mark without Pip's face.
struct SparkleShape: Shape {
    func path(in rect: CGRect) -> SwiftUI.Path {
        let c = CGPoint(x: rect.midX, y: rect.midY), r = min(rect.width, rect.height) / 2, w = r * 0.28
        var p = SwiftUI.Path()
        p.move(to: CGPoint(x: c.x, y: c.y - r))
        p.addQuadCurve(to: CGPoint(x: c.x + r, y: c.y), control: CGPoint(x: c.x + w, y: c.y - w))
        p.addQuadCurve(to: CGPoint(x: c.x, y: c.y + r), control: CGPoint(x: c.x + w, y: c.y + w))
        p.addQuadCurve(to: CGPoint(x: c.x - r, y: c.y), control: CGPoint(x: c.x - w, y: c.y + w))
        p.addQuadCurve(to: CGPoint(x: c.x, y: c.y - r), control: CGPoint(x: c.x - w, y: c.y - w))
        return p
    }
}
