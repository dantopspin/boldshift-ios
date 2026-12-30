import SwiftUI

/// What the Home Screen widget shows (board 124, and 142 at night). Shared, so the app's question previews the real thing.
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
        .minimumScaleFactor(0.7)
        .accessibilityElement(children: .combine)
    }

    /// Pale sky by day. At night a dark sky with a few still stars, or a warm brown once the day is done.
    struct Backdrop: View {
        let state: State
        @Environment(\.colorScheme) private var colorScheme

        /// Across as a share of the width, down in points: above the words at any size.
        private static let stars: [(x: CGFloat, y: CGFloat, radius: CGFloat, opacity: Double)] = [
            (0.07, 18, 1, 0.5), (0.47, 18, 1.2, 0.6), (0.61, 12, 1, 0.45), (0.74, 17, 1.3, 0.7), (0.9, 13, 1, 0.5)
        ]

        var body: some View {
            LinearGradient(colors: state.isDone ? [Palette.goldTint, Palette.card] : [Palette.skyTop, Palette.widgetSky],
                           startPoint: .top, endPoint: .bottom)
                .overlay {
                    if colorScheme == .dark, !state.isDone {
                        Canvas { context, size in
                            for star in Self.stars {
                                let r = star.radius
                                context.fill(SwiftUI.Path(ellipseIn: CGRect(x: star.x * size.width - r, y: star.y - r, width: r * 2, height: r * 2)),
                                             with: .color(Palette.star.opacity(star.opacity)))
                            }
                        }
                    }
                }
                .accessibilityHidden(true)
        }
    }

    private var pip: some View {
        PipArt(mood: state.isDone ? .resting : .happy, part: .whole, silhouette: silhouette)
            .background { if !silhouette { PipGlow() } }
            .accessibilityHidden(true)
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
