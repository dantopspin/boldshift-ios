import SwiftUI
import UIKit

/// BoldShift's own line icons: 24-unit grid, rounded 2-unit strokes in the
/// current foreground colour, plus one small gold spark accent where it helps.
/// Matches the "Final screens" mockups. SF Symbols stay for system actions.
struct BrandIcon: View {
    enum Kind: CaseIterable {
        case climb, practice, growth, you
        case group, phone, present, boundary, interview, write
        case bell, clock, lock, backup, haptic, tent, sound
    }

    let kind: Kind
    var size: CGFloat = 20
    var showsAccent = true

    var body: some View {
        Canvas { context, bounds in
            let unit = min(bounds.width, bounds.height) / 24
            let origin = CGPoint(x: (bounds.width - 24 * unit) / 2, y: (bounds.height - 24 * unit) / 2)
            let stroke = StrokeStyle(lineWidth: 2 * unit, lineCap: .round, lineJoin: .round)
            func p(_ x: CGFloat, _ y: CGFloat) -> CGPoint { CGPoint(x: origin.x + x * unit, y: origin.y + y * unit) }
            func poly(_ pts: [(CGFloat, CGFloat)], closed: Bool = false) -> SwiftUI.Path {
                var path = SwiftUI.Path()
                guard let first = pts.first else { return path }
                path.move(to: p(first.0, first.1))
                for pt in pts.dropFirst() { path.addLine(to: p(pt.0, pt.1)) }
                if closed { path.closeSubpath() }
                return path
            }
            func circle(_ x: CGFloat, _ y: CGFloat, _ r: CGFloat) -> SwiftUI.Path {
                SwiftUI.Path(ellipseIn: CGRect(x: origin.x + (x - r) * unit, y: origin.y + (y - r) * unit,
                                               width: 2 * r * unit, height: 2 * r * unit))
            }
            func rect(_ x: CGFloat, _ y: CGFloat, _ w: CGFloat, _ h: CGFloat, _ r: CGFloat) -> SwiftUI.Path {
                SwiftUI.Path(roundedRect: CGRect(x: origin.x + x * unit, y: origin.y + y * unit, width: w * unit, height: h * unit),
                             cornerRadius: r * unit)
            }
            var lines: [SwiftUI.Path] = []
            var accentFill: [SwiftUI.Path] = []
            var accentStroke: [SwiftUI.Path] = []
            switch kind {
            case .climb:
                lines = [poly([(3,19),(9,10),(12.5,14.5),(15,11),(21,19)], closed: true), poly([(15,11),(15,5)])]
                accentFill = [poly([(15,5),(19,6.5),(15,8)], closed: true)]
            case .practice:
                var bubble = SwiftUI.Path()
                bubble.addRoundedRect(in: CGRect(x: origin.x + 3 * unit, y: origin.y + 5 * unit, width: 18 * unit, height: 12 * unit),
                                      cornerSize: CGSize(width: 2 * unit, height: 2 * unit))
                lines = [bubble, poly([(8,17),(8,20),(12,17)])]
                accentFill = [poly([(12,8.2),(13,10),(14.8,11),(13,12),(12,13.8),(11,12),(9.2,11),(11,10)], closed: true)]
            case .growth:
                lines = [poly([(3,20),(21,20)]), poly([(5,20),(5,16),(9,16),(9,12),(13,12),(13,8),(17,8),(17,20)])]
                accentFill = [circle(19.5, 4.5, 1.9)]
            case .you:
                var drop = SwiftUI.Path()
                drop.move(to: p(12, 3))
                drop.addQuadCurve(to: p(17, 11.5), control: p(17, 7.5))
                drop.addQuadCurve(to: p(7, 11.5), control: p(12, 18.5))
                drop.addQuadCurve(to: p(12, 3), control: p(7, 7.5))
                var shoulders = SwiftUI.Path()
                shoulders.move(to: p(5, 21))
                shoulders.addQuadCurve(to: p(19, 21), control: p(12, 13.5))
                lines = [drop, shoulders]
                accentFill = [circle(12, 11, 1.4)]
            case .group:
                lines = [circle(6, 9, 2.2), circle(12, 7.5, 2.5), circle(18, 9, 2.2),
                         poly([(2.5,19),(4,15.5),(6,15)]), poly([(21.5,19),(20,15.5),(18,15)]),
                         poly([(7.5,20),(9.5,15.5),(12,15),(14.5,15.5),(16.5,20)])]
            case .phone:
                lines = [poly([(5,4),(9,4),(11,9),(8.5,10.5),(13.5,15.5),(15,13),(20,15),(20,19),(18,21),(3,6),(5,4)])]
                var wave = SwiftUI.Path()
                wave.move(to: p(15.5, 3.5)); wave.addQuadCurve(to: p(20.5, 8.5), control: p(20, 4))
                accentStroke = [wave]
            case .present:
                lines = [rect(4, 4, 16, 10, 1), poly([(12,14),(12,18)]), poly([(8,20),(12,18),(16,20)])]
                accentStroke = [poly([(8,11),(8,9.5)]), poly([(11,11),(11,7.5)]), poly([(14,11),(14,9)])]
            case .boundary:
                lines = [poly([(12,3),(19,6),(19,11),(16,17.5),(12,21),(8,17.5),(5,11),(5,6)], closed: true)]
                accentStroke = [poly([(9,12),(11,14),(15,10)])]
            case .interview:
                lines = [rect(3, 7, 18, 13, 2), poly([(9,7),(9,5),(15,5),(15,7)]), poly([(3,13),(21,13)])]
                accentStroke = [poly([(11,13),(13,13)])]
            case .write:
                lines = [poly([(4,20),(8,19),(19,8),(16,5),(5,16)], closed: true)]
                accentStroke = [poly([(14,7),(17,10)])]
            case .bell:
                var bell = SwiftUI.Path()
                bell.move(to: p(6, 16)); bell.addLine(to: p(6, 11))
                bell.addQuadCurve(to: p(18, 11), control: p(12, 2)); bell.addLine(to: p(18, 16))
                bell.addLine(to: p(20, 18)); bell.addLine(to: p(4, 18)); bell.closeSubpath()
                lines = [bell]
                accentFill = [circle(12, 21, 1.4)]
            case .clock:
                lines = [circle(12, 12, 9), poly([(12,7),(12,12),(15,14)])]
            case .lock:
                lines = [rect(5, 11, 14, 10, 2), poly([(8,11),(8,8),(10,5.5),(14,5.5),(16,8),(16,11)])]
                accentFill = [circle(12, 16, 1.5)]
            case .backup:
                lines = [poly([(4,14),(4,19),(6,21),(18,21),(20,19),(20,14)]), poly([(12,3),(12,15)]), poly([(7,8),(12,3),(17,8)])]
            case .haptic:
                lines = [rect(7, 3, 10, 18, 2), poly([(3,9),(3,15)]), poly([(21,9),(21,15)])]
            case .sound:
                lines = [poly([(3,9),(7,9),(12,5),(12,19),(7,15),(3,15)], closed: true)]
                accentStroke = [poly([(15.5,9),(16.6,12),(15.5,15)]), poly([(18.5,6.5),(20.5,12),(18.5,17.5)])]
            case .tent:
                lines = [poly([(3,20),(12,5),(21,20)], closed: true), poly([(9,20),(12,15),(15,20)])]
                accentFill = [circle(12, 5, 1.5)]
            }
            for path in lines { context.stroke(path, with: .foreground, style: stroke) }
            guard showsAccent else { return }
            for path in accentFill { context.fill(path, with: .color(Palette.gold)) }
            for path in accentStroke { context.stroke(path, with: .color(Palette.gold), style: stroke) }
        }
        .frame(width: size, height: size)
        .accessibilityHidden(true)
    }

    /// A template image for places that need `Image`, such as tab items.
    @MainActor static func tabImage(_ kind: Kind) -> Image {
        let renderer = ImageRenderer(content: BrandIcon(kind: kind, size: 26, showsAccent: false).foregroundStyle(Palette.ink))
        renderer.scale = 3
        guard let image = renderer.uiImage else { return Image(systemName: "circle") }
        return Image(uiImage: image.withRenderingMode(.alwaysTemplate))
    }
}

/// The 36 pt rounded tile that starts every row and Practice tile.
struct IconTile: View {
    let kind: BrandIcon.Kind
    let path: Path

    var body: some View {
        BrandIcon(kind: kind, size: 18)
            .foregroundStyle(Palette.accent(for: path))
            .frame(width: Metrics.iconTile, height: Metrics.iconTile)
            .background(Palette.tint(for: path), in: RoundedRectangle(cornerRadius: Metrics.iconTileRadius))
            // Always beside a text label that says what it is, so VoiceOver skips it.
            .accessibilityHidden(true)
    }
}

/// One title style for every tab: Bricolage, an optional secondary line
/// and trailing control. Scrollable accessibility layouts allow full wrapping.
struct ScreenTitle<Trailing: View>: View {
    let title: LocalizedStringKey
    var subtitle: String? = nil
    /// When set, the grey line is a quiet link (Climb: opens the camp guide).
    var subtitleAction: (() -> Void)? = nil
    @ViewBuilder var trailing: Trailing
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    init(_ title: LocalizedStringKey, subtitle: String? = nil, @ViewBuilder trailing: () -> Trailing) {
        self.title = title
        self.subtitle = subtitle
        self.trailing = trailing()
    }

    var body: some View {
        VStack(alignment: .leading, spacing: Space.tight) {
            Text(title).typography(.display)
                .lineLimit(dynamicTypeSize.isAccessibilitySize ? nil : 2)
                .minimumScaleFactor(dynamicTypeSize.isAccessibilitySize ? 1 : 0.7)
                .fixedSize(horizontal: false, vertical: dynamicTypeSize.isAccessibilitySize)
                .accessibilityAddTraits(.isHeader)
            if subtitle != nil || Trailing.self != EmptyView.self {
                if dynamicTypeSize.isAccessibilitySize {
                    VStack(alignment: .leading, spacing: Space.close) {
                        subtitleText.fixedSize(horizontal: false, vertical: true)
                        trailing
                    }
                } else {
                    // The trailing control drops below the subtitle when there's no room.
                    ViewThatFits(in: .horizontal) {
                        HStack(spacing: Space.beside) {
                            subtitleText.lineLimit(1)
                            Spacer(minLength: 0)
                            trailing
                        }
                        VStack(alignment: .leading, spacing: Space.close) {
                            subtitleText.fixedSize(horizontal: false, vertical: true)
                            trailing
                        }
                    }
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    @ViewBuilder private var subtitleText: some View {
        if let subtitle, let subtitleAction {
            Button(action: subtitleAction) {
                HStack(spacing: Space.tight) {
                    Text(subtitle).typography(.caption).foregroundStyle(Palette.inkSecondary)
                    Image(systemName: "chevron.right").font(.caption2.weight(.bold)).foregroundStyle(Palette.inkSecondary)
                        .accessibilityHidden(true)
                }
                .frame(minHeight: Metrics.minTapTarget)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .padding(.vertical, dynamicTypeSize.isAccessibilitySize ? 0 : -Space.beside)
        } else if let subtitle {
            Text(subtitle).typography(.caption).foregroundStyle(Palette.inkSecondary)
        }
    }
}

extension ScreenTitle where Trailing == EmptyView {
    init(_ title: LocalizedStringKey, subtitle: String? = nil, subtitleAction: (() -> Void)? = nil) {
        self.title = title
        self.subtitle = subtitle
        self.subtitleAction = subtitleAction
        self.trailing = EmptyView()
    }
}

/// Uppercase eyebrow above a section's card.
struct Eyebrow: View {
    let text: LocalizedStringKey
    init(_ text: LocalizedStringKey) { self.text = text }
    var body: some View {
        Text(text)
            .typography(.caption)
            .textCase(.uppercase)
            .tracking(0.5)
            .foregroundStyle(Palette.inkSecondary)
            .accessibilityAddTraits(.isHeader)
    }
}

/// Icon tile + label, the start of every settings-style row.
struct RowLabel: View {
    let kind: BrandIcon.Kind
    let path: Path
    let title: LocalizedStringKey

    var body: some View {
        HStack(spacing: Space.beside) {
            IconTile(kind: kind, path: path)
            // Wrapped labels stay left-aligned (buttons centre multi-line text by default).
            Text(title).typography(.label).multilineTextAlignment(.leading)
        }
        .frame(minHeight: Metrics.minTapTarget)
    }
}
