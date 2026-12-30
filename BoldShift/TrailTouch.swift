import SwiftUI

// The parts of the trail that answer a touch (DESIGN.md 42, boards 279 and 280). They're drawn
// apart from the scene, so a touch moves one small picture and not the whole mountain.
// `s` is the scene's scale: points per unit of the 390 × 844 drawing.

/// A numbered stop, or the next camp's tent.
struct TrailStop: Equatable {
    enum Place { case near, middle, far }
    let place: Place
    let number: Int
    /// A tent stands for the camp, however far it still is.
    var tent = false

    var isCamp: Bool { tent || (number % 7 == 0 && number <= 56) }
    var centre: CGPoint {
        switch place {
        case .near: CGPoint(x: 160, y: 500)
        case .middle: CGPoint(x: 150, y: 430)
        case .far: CGPoint(x: 175, y: 370)
        }
    }
    /// Half width, half height and thickness.
    fileprivate var size: (rx: CGFloat, ry: CGFloat, side: CGFloat) {
        switch place {
        case .near: (30, 8, 6)
        case .middle: (19, 5.5, 4)
        case .far: (10, 3.5, 3)
        }
    }
    fileprivate var font: CGFloat {
        switch place {
        case .near: 11
        case .middle: 8
        case .far: 5
        }
    }
}

/// Rocks when touched. A camp opens; a step ahead only says its number.
struct TrailStopView: View {
    let stop: TrailStop
    let s: CGFloat
    /// Its number is showing.
    let lit: Bool
    let action: () -> Void
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.colorScheme) private var colorScheme
    @State private var rocks = 0

    var body: some View {
        let side = max(Metrics.minTapTarget, (stop.size.rx * 2 + 4) * s)
        Button {
            if !reduceMotion { rocks += 1 }
            action()
        } label: {
            Canvas { context, size in draw(context, size) }
                .frame(width: side, height: Metrics.minTapTarget)
                .keyframeAnimator(initialValue: 0.0, trigger: rocks) { stone, angle in
                    stone.rotationEffect(.degrees(angle))
                } keyframes: { _ in
                    CubicKeyframe(-9, duration: 0.12)
                    CubicKeyframe(7, duration: 0.16)
                    CubicKeyframe(-4, duration: 0.16)
                    CubicKeyframe(0, duration: 0.18)
                }
        }
        .buttonStyle(PressableButtonStyle())
        .accessibilityHidden(true)
    }

    private func draw(_ context: GraphicsContext, _ size: CGSize) {
        func ellipse(_ dx: CGFloat, _ dy: CGFloat, _ rx: CGFloat, _ ry: CGFloat) -> SwiftUI.Path {
            SwiftUI.Path(ellipseIn: CGRect(x: size.width / 2 + (dx - rx) * s, y: size.height / 2 + (dy - ry) * s, width: rx * 2 * s, height: ry * 2 * s))
        }
        let (rx, ry, thick) = stop.size
        let edge = stop.isCamp ? Palette.tentSide : Palette.stopSide
        context.fill(SwiftUI.Path(CGRect(x: size.width / 2 - rx * s, y: size.height / 2, width: rx * 2 * s, height: thick * s)), with: .color(edge))
        context.fill(ellipse(0, thick, rx, ry), with: .color(edge))
        let top = ellipse(0, 0, rx, ry)
        context.fill(top, with: .color(stop.isCamp || lit ? Palette.goldTint : Palette.stone))
        if stop.tent {
            var tent = SwiftUI.Path()
            tent.move(to: CGPoint(x: size.width / 2 - 6 * s, y: size.height / 2))
            tent.addLine(to: CGPoint(x: size.width / 2, y: size.height / 2 - 11 * s))
            tent.addLine(to: CGPoint(x: size.width / 2 + 6 * s, y: size.height / 2))
            tent.closeSubpath()
            context.fill(tent, with: .color(Palette.gold))
            context.stroke(tent, with: .color(Palette.tentLine), style: StrokeStyle(lineWidth: 1.2 * s, lineJoin: .round))
            context.fill(ellipse(11, -3, 2.4, 2.4), with: .color(Palette.ember.opacity(0.9)))
        } else {
            context.stroke(top, with: .color(lit ? Palette.gold : Palette.hairline), lineWidth: s)
            context.draw(Text("\(stop.number)").font(Typography.font(.cardTitle, size: stop.font * s))
                            .foregroundStyle(stop.isCamp || lit ? Palette.goldText : colorScheme == .dark ? Palette.onAction : Palette.inkSecondary),
                         at: CGPoint(x: size.width / 2, y: size.height / 2 + 0.5 * s))
        }
    }
}

/// The summit flag: two waves, and how far it still is.
struct TrailFlagView: View {
    let s: CGFloat
    let lit: Bool
    let action: () -> Void
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var waves = 0

    var body: some View {
        Button {
            if !reduceMotion { waves += 1 }
            action()
        } label: {
            ZStack {
                Circle().fill(Palette.pipGlow.opacity(lit ? 0.85 : 0.5)).frame(width: 36 * s, height: 36 * s)
                Capsule().fill(Palette.goldText).frame(width: 2 * s, height: 26 * s)
                Color.clear.frame(width: 12 * s, height: 9 * s)
                    .keyframeAnimator(initialValue: CGFloat(0), trigger: waves) { room, bend in
                        room.overlay { WavingPennant(bend: bend).fill(Palette.gold) }
                            .scaleEffect(1 + abs(bend) * 0.3, anchor: .leading)
                    } keyframes: { _ in
                        CubicKeyframe(1, duration: 0.18)
                        CubicKeyframe(-1, duration: 0.24)
                        CubicKeyframe(1, duration: 0.24)
                        CubicKeyframe(-0.6, duration: 0.24)
                        CubicKeyframe(0, duration: 0.24)
                    }
                    .offset(x: 6 * s, y: -7.5 * s)
            }
            .frame(width: max(Metrics.minTapTarget, 36 * s), height: max(Metrics.minTapTarget, 36 * s))
        }
        .buttonStyle(PressableButtonStyle())
        .accessibilityHidden(true)
    }
}

/// A pennant whose edges bend one way, then the other. Straight at 0.
private struct WavingPennant: Shape {
    var bend: CGFloat
    func path(in rect: CGRect) -> SwiftUI.Path {
        let sway = bend * rect.height * 0.5
        var path = SwiftUI.Path()
        path.move(to: rect.origin)
        path.addQuadCurve(to: CGPoint(x: rect.maxX, y: rect.midY + sway * 0.4), control: CGPoint(x: rect.midX, y: rect.minY + rect.height * 0.25 - sway))
        path.addQuadCurve(to: CGPoint(x: rect.minX, y: rect.maxY), control: CGPoint(x: rect.midX, y: rect.maxY - rect.height * 0.25 - sway))
        path.closeSubpath()
        return path
    }
}

/// The platform of a step just done opens what was kept from it. It's drawn by the scene;
/// this is the light around it while it's pressed.
struct DonePlatformStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .contentShape(Ellipse())
            .background { Ellipse().stroke(Palette.gold, lineWidth: Stroke.selected).opacity(configuration.isPressed ? 1 : 0) }
            .haptic(.press, trigger: configuration.isPressed) { _, down in down }
    }
}

/// Where the scenery was last touched, in the scene's own points.
struct SceneryTouch: Equatable {
    var point: CGPoint = .zero
    var count = 0
}

/// One soft ring under the finger, on hills, sky and sun alike. With Reduce Motion it only fades.
struct SceneryRipple: View {
    let touch: SceneryTouch
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    private struct Ring { var scale: CGFloat = 0.3; var opacity = 0.0 }

    var body: some View {
        Circle().fill(Palette.pipWhite.opacity(0.25))
            .overlay { Circle().strokeBorder(Palette.pipWhite, lineWidth: Stroke.selected) }
            .frame(width: 88, height: 88)
            .keyframeAnimator(initialValue: Ring(), trigger: touch.count) { [reduceMotion] ring, value in
                ring.scaleEffect(reduceMotion ? 0.6 : value.scale).opacity(value.opacity)
            } keyframes: { _ in
                KeyframeTrack(\.scale) {
                    MoveKeyframe(0.3)
                    CubicKeyframe(1, duration: 0.6)
                }
                KeyframeTrack(\.opacity) {
                    LinearKeyframe(0.9, duration: 0.08)
                    LinearKeyframe(0, duration: 0.52)
                }
            }
            .position(touch.point)
            .allowsHitTesting(false)
            .accessibilityHidden(true)
    }
}

/// A cloud drifts away from a finger close by, then comes back.
struct TrailCloudView: View {
    /// The two puffs, as (x, y, half width, half height) on the drawing.
    let puffs: [(CGFloat, CGFloat, CGFloat, CGFloat)]
    let s: CGFloat
    let oy: CGFloat
    let touch: SceneryTouch
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var drifts = 0
    @State private var away: CGFloat = 1

    private var centre: CGPoint { CGPoint(x: puffs[0].0 * s, y: oy + puffs[0].1 * s) }

    var body: some View {
        ZStack {
            ForEach(puffs.indices, id: \.self) { index in
                let puff = puffs[index]
                Ellipse().fill(Palette.cloud.opacity(0.85))
                    .frame(width: puff.2 * 2 * s, height: puff.3 * 2 * s)
                    .offset(x: (puff.0 - puffs[0].0) * s, y: (puff.1 - puffs[0].1) * s)
            }
        }
        .keyframeAnimator(initialValue: CGFloat(0), trigger: drifts) { [away] cloud, drift in
            cloud.offset(x: drift * away * 26 * s)
        } keyframes: { _ in
            CubicKeyframe(1, duration: 0.7)
            CubicKeyframe(0, duration: 1.5)
        }
        .position(centre)
        .allowsHitTesting(false)
        .accessibilityHidden(true)
        .onChange(of: touch) { _, touch in
            guard !reduceMotion, abs(touch.point.x - centre.x) < 60 * s, abs(touch.point.y - centre.y) < 34 * s else { return }
            away = touch.point.x > centre.x ? -1 : 1
            drifts += 1
        }
    }
}
