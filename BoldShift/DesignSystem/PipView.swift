import SwiftUI

/// Pip as drawn in the final mockups (DESIGN.md 7): a gold flame with arms, feet,
/// a face and an optional glow. Geometry is the mockup's, on a 68 × 68 unit box
/// centred on x = 0 and spanning y −58…10, so every surface draws the same Pip.
struct PipView: View {
    /// Mockup 33: the six faces the rehearsal engine names, plus the everyday happy one.
    enum Mood { case happy, welcoming, curious, listening, encouraging, celebrating, resting }
    /// Width and height of the whole box, glow included.
    var size: CGFloat
    var mood: Mood = .happy
    var glow = true
    /// Opt in only on the uncovered main trail and welcome moment. All other
    /// poses (including cards, sheets and illustrations) are static by default.
    var idle = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.scenePhase) private var scenePhase
    @State private var visible = false
    @State private var lowPower = ProcessInfo.processInfo.isLowPowerModeEnabled

    var body: some View {
        let moving = idle && visible && scenePhase == .active && !reduceMotion && !lowPower && mood != .resting
        // Time-driven idle motion: it never animates layout, so Pip stays put in
        // scroll views and sheets. Paused (static) when it shouldn't move.
        TimelineView(.animation(minimumInterval: 1 / 30, paused: !moving)) { context in
            let t = moving ? context.date.timeIntervalSinceReferenceDate : 0
            let pulse = (1 - cos(t * 2 * .pi / 2.2)) / 2
            let bob = (1 - cos(t * 2 * .pi / 2.6)) / 2
            ZStack {
                if glow && mood != .resting {
                    Circle()
                        .fill(RadialGradient(colors: [Palette.pipGlow.opacity(0.75), Palette.pipGlow.opacity(0)],
                                             center: .center, startRadius: 0, endRadius: size / 2))
                        .scaleEffect(1 + 0.08 * pulse)
                        .opacity(0.75 + 0.25 * pulse)
                }
                PipBody(mood: mood)
                    .rotationEffect(.degrees(mood == .curious ? -9 : mood == .listening ? 6 : 0), anchor: .bottom)
                    .offset(y: -size * 0.04 * bob)
            }
        }
        .frame(width: size, height: size)
        // Pip is the brand's companion, drawn beside text that carries the meaning.
        .accessibilityHidden(true)
        .onAppear { visible = true }
        .onDisappear { visible = false }
        .onReceive(NotificationCenter.default.publisher(for: .NSProcessInfoPowerStateDidChange)) { _ in
            lowPower = ProcessInfo.processInfo.isLowPowerModeEnabled
        }
    }
}

/// The flame, belly, arms, feet and face, without the glow.
private struct PipBody: View {
    let mood: PipView.Mood
    var body: some View {
        Canvas { context, bounds in
            let unit = min(bounds.width, bounds.height) / 68
            func p(_ x: CGFloat, _ y: CGFloat) -> CGPoint {
                CGPoint(x: bounds.width / 2 + x * unit, y: bounds.height / 2 + (y + 24) * unit)
            }
            func ellipse(_ x: CGFloat, _ y: CGFloat, _ rx: CGFloat, _ ry: CGFloat) -> SwiftUI.Path {
                SwiftUI.Path(ellipseIn: CGRect(x: p(x, y).x - rx * unit, y: p(x, y).y - ry * unit,
                                               width: rx * 2 * unit, height: ry * 2 * unit))
            }
            var flame = SwiftUI.Path()
            flame.move(to: p(0, -54))
            flame.addCurve(to: p(22, -18), control1: p(10, -42), control2: p(22, -34))
            flame.addCurve(to: p(0, 1), control1: p(22, -5), control2: p(12, 1))
            flame.addCurve(to: p(-22, -18), control1: p(-12, 1), control2: p(-22, -5))
            flame.addCurve(to: p(-8, -44), control1: p(-22, -30), control2: p(-12, -34))
            flame.addCurve(to: p(0, -34), control1: p(-6, -36), control2: p(-2, -34))
            flame.addCurve(to: p(0, -54), control1: p(2, -40), control2: p(-2, -46))
            flame.closeSubpath()

            let limb = StrokeStyle(lineWidth: 4 * unit, lineCap: .round)
            var arms = SwiftUI.Path()
            func arm(_ points: [(CGFloat, CGFloat)]) {
                arms.move(to: p(points[0].0, points[0].1))
                for point in points.dropFirst() { arms.addLine(to: p(point.0, point.1)) }
            }
            switch mood {
            case .happy: arm([(-20, -14), (-28, -21)]); arm([(20, -14), (28, -23)])
            case .welcoming: arm([(-20, -14), (-28, -21)]); arm([(19, -20), (25, -38)])
            case .curious: arm([(-20, -12), (-27, -14)]); arm([(20, -16), (29, -27), (24, -35)])
            case .listening: arm([(-20, -12), (-27, -14)]); arm([(19, -22), (26, -32)])
            case .encouraging: arm([(-20, -14), (-28, -21)]); arm([(19, -18), (28, -30)])
            case .celebrating: arm([(-19, -20), (-29, -34)]); arm([(19, -20), (29, -34)])
            case .resting: arm([(-20, -10), (-26, -6)]); arm([(20, -10), (26, -6)])
            }
            let limbColor = mood == .resting ? Palette.pipDimShade : Palette.pipLimb
            context.stroke(arms, with: .color(limbColor), style: StrokeStyle(lineWidth: 4 * unit, lineCap: .round, lineJoin: .round))
            if mood == .welcoming { context.fill(ellipse(25, -38, 3.2, 3.2), with: .color(limbColor)) }
            if mood == .curious { context.fill(ellipse(24, -35, 3, 3), with: .color(limbColor)) }
            if mood == .listening { context.fill(ellipse(26, -32, 3, 3), with: .color(limbColor)) }
            if mood == .encouraging { context.fill(ellipse(28, -30, 3.4, 3.4), with: .color(limbColor)) }
            _ = limb
            context.fill(ellipse(-7, 1, 5, 2.6), with: .color(limbColor))
            context.fill(ellipse(7, 1, 5, 2.6), with: .color(limbColor))

            let resting = mood == .resting
            context.fill(flame, with: .radialGradient(
                Gradient(stops: [.init(color: resting ? Palette.pipDimLight : Palette.pipLight, location: 0),
                                 .init(color: resting ? Palette.pipDimMid : Palette.pipMid, location: 0.6),
                                 .init(color: resting ? Palette.pipDimShade : Palette.pipShade, location: 1)]),
                center: p(-4.4, -32), startRadius: 0, endRadius: 40 * unit))
            context.fill(ellipse(0, -13, 12, 10), with: .color(Palette.pipBelly.opacity(0.9)))
            var shine = SwiftUI.Path()
            shine.move(to: p(-14, -30))
            shine.addCurve(to: p(-6, -44), control1: p(-14, -38), control2: p(-9, -42))
            context.stroke(shine, with: .color(Palette.card.opacity(0.55)),
                           style: StrokeStyle(lineWidth: 2.4 * unit, lineCap: .round))

            if mood == .resting {
                // Closed eyes and a small round mouth: asleep until tomorrow.
                var eyes = SwiftUI.Path()
                eyes.move(to: p(-10, -18)); eyes.addLine(to: p(-4, -18))
                eyes.move(to: p(4, -18)); eyes.addLine(to: p(10, -18))
                context.stroke(eyes, with: .color(Palette.onGold), style: StrokeStyle(lineWidth: 2.2 * unit, lineCap: .round))
                context.fill(ellipse(0, -10, 2.2, 1.6), with: .color(Palette.onGold))
                return
            }
            let ink = Palette.onGold
            let line = StrokeStyle(lineWidth: 2.2 * unit, lineCap: .round)
            func openEyes(_ dx: CGFloat = 0) {
                for x in [-7, 7] as [CGFloat] {
                    context.fill(ellipse(x + dx, -19, 2.7, 3.5), with: .color(ink))
                    context.fill(ellipse(x + dx + 0.8, -20.3, 1, 1), with: .color(Palette.card))
                }
            }
            func arcs(_ y: CGFloat, up: Bool, width: CGFloat = 2.2) {
                var path = SwiftUI.Path()
                for x in [-7, 7] as [CGFloat] {
                    path.move(to: p(x - 3.5, y)); path.addQuadCurve(to: p(x + 3.5, y), control: p(x, up ? y - 5 : y + 4))
                }
                context.stroke(path, with: .color(ink), style: StrokeStyle(lineWidth: width * unit, lineCap: .round))
            }
            func openMouth() {
                var mouth = SwiftUI.Path()
                mouth.move(to: p(-5, -11)); mouth.addQuadCurve(to: p(5, -11), control: p(0, -3)); mouth.closeSubpath()
                context.fill(mouth, with: .color(ink))
            }
            func smile(_ depth: CGFloat = -7, half: CGFloat = 4) {
                var path = SwiftUI.Path()
                path.move(to: p(-half, -11)); path.addQuadCurve(to: p(half, -11), control: p(0, depth))
                context.stroke(path, with: .color(ink), style: StrokeStyle(lineWidth: 1.9 * unit, lineCap: .round))
            }
            switch mood {
            case .happy: openEyes(); smile()
            case .welcoming: openEyes(); openMouth()
            case .curious:
                openEyes(1.5)
                var brow = SwiftUI.Path(); brow.move(to: p(3, -25)); brow.addLine(to: p(9, -27))
                context.stroke(brow, with: .color(ink), style: StrokeStyle(lineWidth: 1.6 * unit, lineCap: .round))
                context.fill(ellipse(1, -10, 2, 2.4), with: .color(ink))
            case .listening: arcs(-19, up: false); smile(-8, half: 3)
            case .encouraging: openEyes(); arcs(-25, up: true, width: 1.6); smile(-6, half: 5)
            case .celebrating: arcs(-18, up: true); openMouth()
            case .resting: break
            }
            _ = line
            for x in [-12, 12] as [CGFloat] {
                context.fill(ellipse(x, -13, 2.2, 2.2), with: .color(Palette.pipCheek.opacity(0.45)))
            }
        }
    }
}
