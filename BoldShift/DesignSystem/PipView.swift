import SwiftUI

/// Pip as drawn in the final mockups (DESIGN.md 7): a gold flame with arms, feet,
/// a face and an optional glow. Geometry is the mockup's, on a 68 × 68 unit box
/// centred on x = 0 and spanning y −58…10, so every surface draws the same Pip.
struct PipView: View {
    /// Width and height of the whole box, glow included.
    var size: CGFloat
    var glow = true
    /// The idle flicker and hop from DESIGN.md 8.2. Off under Reduce Motion.
    var idle = true
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        let moving = idle && !reduceMotion
        ZStack {
            if glow {
                Circle()
                    .fill(RadialGradient(colors: [Palette.pipGlow.opacity(0.75), Palette.pipGlow.opacity(0)],
                                         center: .center, startRadius: 0, endRadius: size / 2))
                    .phaseAnimator(moving ? [false, true] : [false]) { glow, on in
                        glow.scaleEffect(on ? 1.08 : 1).opacity(on ? 1 : 0.75)
                    } animation: { _ in Motion.pipPulse }
            }
            PipBody()
                .phaseAnimator(moving ? [0, 1] : [0]) { body, phase in
                    body.offset(y: phase == 1 ? -size * 0.04 : 0)
                } animation: { _ in Motion.pipHop }
        }
        .frame(width: size, height: size)
        .accessibilityHidden(true)
    }
}

/// The flame, belly, arms, feet and face, without the glow.
private struct PipBody: View {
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
            context.stroke(arms, with: .color(Palette.pipLimb), style: limb)
            context.fill(ellipse(-7, 1, 5, 2.6), with: .color(Palette.pipLimb))
            context.fill(ellipse(7, 1, 5, 2.6), with: .color(Palette.pipLimb))

            context.fill(flame, with: .radialGradient(
                Gradient(stops: [.init(color: Palette.pipLight, location: 0), .init(color: Palette.pipMid, location: 0.55),
                                 .init(color: Palette.pipShade, location: 1)]),
                center: p(-4.4, -32), startRadius: 0, endRadius: 40 * unit))
            context.fill(ellipse(0, -13, 12, 10), with: .color(Palette.pipBelly.opacity(0.9)))
            var shine = SwiftUI.Path()
            shine.move(to: p(-14, -30))
            shine.addCurve(to: p(-6, -44), control1: p(-14, -38), control2: p(-9, -42))
            context.stroke(shine, with: .color(Palette.card.opacity(0.55)),
                           style: StrokeStyle(lineWidth: 2.4 * unit, lineCap: .round))

            for x in [-7, 7] as [CGFloat] {
                context.fill(ellipse(x, -19, 2.7, 3.5), with: .color(Palette.onGold))
                context.fill(ellipse(x + 0.8, -20.3, 1, 1), with: .color(Palette.card))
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
