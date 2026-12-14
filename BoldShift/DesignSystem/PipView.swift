import SwiftUI

/// Pip as drawn in the final mockups (DESIGN.md 7): a gold flame with arms, feet,
/// a face and an optional glow. Geometry is the mockup's, on a 68 × 68 unit box
/// centred on x = 0 and spanning y −58…10, so every surface draws the same Pip.
struct PipView: View {
    enum Mood { case happy, celebrating, resting }
    /// Width and height of the whole box, glow included.
    var size: CGFloat
    var mood: Mood = .happy
    var glow = true
    /// The idle flicker and hop from DESIGN.md 8.2. Off under Reduce Motion.
    var idle = true
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        let moving = idle && !reduceMotion && mood != .resting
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
                    .offset(y: -size * 0.04 * bob)
            }
        }
        .frame(width: size, height: size)
        .accessibilityHidden(true)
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
            arms.move(to: p(-20, -14)); arms.addLine(to: p(-28, -21))
            arms.move(to: p(20, -14)); arms.addLine(to: p(28, -23))
            let limbColor = mood == .resting ? Palette.pipDimShade : Palette.pipLimb
            context.stroke(arms, with: .color(limbColor), style: limb)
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
            if mood == .celebrating {
                // Happy closed eyes, as in the celebration mockups.
                var eyes = SwiftUI.Path()
                for x in [-7, 7] as [CGFloat] {
                    eyes.move(to: p(x - 3.5, -18)); eyes.addQuadCurve(to: p(x + 3.5, -18), control: p(x, -23))
                }
                context.stroke(eyes, with: .color(Palette.onGold), style: StrokeStyle(lineWidth: 2.2 * unit, lineCap: .round))
            } else {
                for x in [-7, 7] as [CGFloat] {
                    context.fill(ellipse(x, -19, 2.7, 3.5), with: .color(Palette.onGold))
                    context.fill(ellipse(x + 0.8, -20.3, 1, 1), with: .color(Palette.card))
                }
            }
            for x in [-12, 12] as [CGFloat] {
                context.fill(ellipse(x, -13, 2.2, 2.2), with: .color(Palette.pipCheek.opacity(0.45)))
            }
            var smile = SwiftUI.Path()
            smile.move(to: p(-4, -11))
            smile.addQuadCurve(to: p(4, -11), control: p(0, -7))
            context.stroke(smile, with: .color(Palette.onGold), style: StrokeStyle(lineWidth: 1.8 * unit, lineCap: .round))
        }
    }
}
