import SwiftUI

/// The small scene above a step (boards 161 and 169): the land of this part of the climb, one
/// thing that says what kind of step it is, and Pip about to do it. Decoration: the title says it all.
struct TaskSceneView: View {
    let scene: TaskScene
    /// 1 to 60: the land changes with the climb, as on the trail.
    let step: Int
    /// The thumb is on the slider: Pip stops chatting and means it.
    var going = false
    @Environment(\.colorScheme) private var colorScheme

    /// The drawing's own size. It's scaled to the width and stands on the lower edge.
    private static let canvas = CGSize(width: 390, height: 372)
    private static let ground: CGFloat = 316
    private static let pip = CGSize(width: 136, height: 136)
    private static let outline = StrokeStyle(lineWidth: 4, lineCap: .round, lineJoin: .round)

    var body: some View {
        GeometryReader { geometry in
            let s = geometry.size.width / Self.canvas.width
            let top = geometry.size.height - Self.canvas.height * s
            ZStack(alignment: .topLeading) {
                Canvas { context, size in
                    context.fill(SwiftUI.Path(CGRect(origin: .zero, size: size)), with: .linearGradient(
                        Gradient(colors: [Palette.skyTop, Palette.skyBottom]), startPoint: .zero, endPoint: CGPoint(x: 0, y: size.height)))
                    if colorScheme == .dark { NightSky.draw(in: context, scale: s) }
                    context.translateBy(x: 0, y: top)
                    context.scaleBy(x: s, y: s)
                    drawLand(context)
                    drawThing(context)
                }
                PipView(size: Self.pip.width * s, mood: going ? .determined : mood, part: .whole)
                    .position(x: 130 * s, y: top + (322 - Self.pip.height / 2) * s)
                if let line, !going {
                    Text(line).typography(.cardTitle)
                        .foregroundStyle(Palette.ink)
                        .dynamicTypeSize(.large) // part of the picture
                        .padding(.horizontal, Inset.chip).padding(.vertical, Space.close)
                        .background(Palette.card, in: RoundedRectangle(cornerRadius: Metrics.chipCardRadius))
                        .elevation(.raised)
                        .fixedSize()
                        .position(x: 134 * s, y: top + 150 * s)
                        .transition(.opacity)
                }
            }
        }
        .clipped()
        .accessibilityHidden(true)
    }

    private var mood: PipView.Mood {
        switch scene {
        case .notice: .relieved
        case .ask, .talk: .happy
        case .speak, .decline: .determined
        }
    }

    private var line: LocalizedStringKey? {
        switch scene {
        case .ask: "Excuse me…"
        case .talk: "I think…"
        case .decline: "No, thanks"
        case .notice, .speak: nil
        }
    }

    // MARK: Drawing

    private var land: [Color] {
        switch (step - 1) / 7 + 1 {
        case ...3: [Palette.hillFar, Palette.hillMid, Palette.hillSlope]
        case 4...6: [Palette.forestFar, Palette.forestMid, Palette.forestSlope]
        default: [Palette.snowFar, Palette.snowMid, Palette.snowSlope]
        }
    }

    private func drawLand(_ context: GraphicsContext) {
        context.fill(SwiftUI.Path(ellipseIn: CGRect(x: 286, y: 63, width: 68, height: 68)), with: .color(Palette.sun))
        let bottom = Self.canvas.height + 1
        var far = SwiftUI.Path()
        far.addLines([CGPoint(x: 0, y: 252), CGPoint(x: 78, y: 188), CGPoint(x: 140, y: 234), CGPoint(x: 242, y: 164),
                      CGPoint(x: 390, y: 246), CGPoint(x: 390, y: bottom), CGPoint(x: 0, y: bottom)])
        context.fill(far, with: .color(land[0]))
        func hill(_ start: CGFloat, _ one: CGPoint, _ two: CGPoint, _ end: CGFloat, _ color: Color) {
            var path = SwiftUI.Path()
            path.move(to: CGPoint(x: 0, y: start))
            path.addCurve(to: CGPoint(x: 390, y: end), control1: one, control2: two)
            path.addLine(to: CGPoint(x: 390, y: bottom))
            path.addLine(to: CGPoint(x: 0, y: bottom))
            context.fill(path, with: .color(color))
        }
        hill(274, CGPoint(x: 117, y: 226), CGPoint(x: 242, y: 296), 250, land[1])
        hill(296, CGPoint(x: 117, y: 268), CGPoint(x: 257, y: 306), 284, land[2])
        // The land runs out into the page: no hard edge above the words.
        let fade = CGRect(x: 0, y: 302, width: 390, height: bottom - 302)
        context.fill(SwiftUI.Path(fade), with: .linearGradient(
            Gradient(stops: [.init(color: Palette.ground.opacity(0), location: 0), .init(color: Palette.ground.opacity(0.7), location: 0.6),
                             .init(color: Palette.ground, location: 1)]),
            startPoint: CGPoint(x: 0, y: fade.minY), endPoint: CGPoint(x: 0, y: fade.maxY)))
        context.fill(SwiftUI.Path(ellipseIn: CGRect(x: 84, y: 315, width: 92, height: 14)), with: .color(Palette.pipOutline.opacity(0.18)))
    }

    private func drawThing(_ context: GraphicsContext) {
        switch scene {
        case .notice, .talk: drawBench(context, x: 222)
        case .ask: drawStall(context, x: 236)
        case .speak: drawMicrophone(context, x: 290)
        case .decline: drawBoxes(context, x: 240)
        }
    }

    private func piece(_ context: GraphicsContext, _ path: SwiftUI.Path, _ fill: Color?) {
        if let fill { context.fill(path, with: .color(fill)) }
        context.stroke(path, with: .color(Palette.pipOutline), style: Self.outline)
    }
    private func box(_ x: CGFloat, _ y: CGFloat, _ width: CGFloat, _ height: CGFloat, _ radius: CGFloat) -> SwiftUI.Path {
        SwiftUI.Path(roundedRect: CGRect(x: x, y: y, width: width, height: height), cornerRadius: radius)
    }
    private func line(_ points: (CGFloat, CGFloat)...) -> SwiftUI.Path {
        var path = SwiftUI.Path()
        path.addLines(points.map { CGPoint(x: $0.0, y: $0.1) })
        return path
    }

    /// A small counter with an awning.
    private func drawStall(_ context: GraphicsContext, x: CGFloat) {
        let y = Self.ground
        piece(context, line((x + 8, y - 58), (x + 8, y - 126)), nil)
        piece(context, line((x + 104, y - 58), (x + 104, y - 126)), nil)
        piece(context, box(x, y - 58, 112, 58, 6), Palette.propCream)
        for (index, dx) in [CGFloat(36), 58, 80].enumerated() {
            piece(context, SwiftUI.Path(ellipseIn: CGRect(x: x + dx - 10, y: y - 80, width: 20, height: 20)),
                  index == 1 ? Palette.pipGlow : Palette.pipOrange)
        }
        for index in 0..<4 {
            let left = x - 6 + CGFloat(index) * 31
            var flap = SwiftUI.Path()
            flap.move(to: CGPoint(x: left, y: y - 126))
            flap.addLine(to: CGPoint(x: left + 31, y: y - 126))
            flap.addLine(to: CGPoint(x: left + 31, y: y - 112))
            flap.addCurve(to: CGPoint(x: left, y: y - 112), control1: CGPoint(x: left + 31, y: y - 95), control2: CGPoint(x: left, y: y - 95))
            flap.closeSubpath()
            piece(context, flap, index.isMultiple(of: 2) ? Palette.propBlue : Palette.propCream)
        }
        piece(context, box(x - 6, y - 146, 124, 22, 7), Palette.propBlue)
    }

    private func drawMicrophone(_ context: GraphicsContext, x: CGFloat) {
        let y = Self.ground
        piece(context, line((x - 22, y), (x + 22, y)), nil)
        piece(context, line((x, y), (x, y - 96), (x - 16, y - 112)), nil)
        let head = box(-11, -16, 22, 32, 11).applying(CGAffineTransform(rotationAngle: -42 * .pi / 180))
            .offsetBy(dx: x - 25, dy: y - 120)
        piece(context, head, Palette.pipOrange)
    }

    /// A bench under a tree.
    private func drawBench(_ context: GraphicsContext, x: CGFloat) {
        let y = Self.ground
        context.stroke(line((x + 92, y - 6), (x + 92, y - 92)), with: .color(Palette.propTrunk), style: StrokeStyle(lineWidth: 9, lineCap: .round))
        var crown = SwiftUI.Path()
        crown.move(to: CGPoint(x: x + 92, y: y - 168))
        crown.addCurve(to: CGPoint(x: x + 92, y: y - 84), control1: CGPoint(x: x + 146, y: y - 168), control2: CGPoint(x: x + 146, y: y - 84))
        crown.addCurve(to: CGPoint(x: x + 92, y: y - 168), control1: CGPoint(x: x + 38, y: y - 84), control2: CGPoint(x: x + 38, y: y - 168))
        crown.closeSubpath()
        piece(context, crown, Palette.propLeaf)
        piece(context, line((x, y), (x, y - 30)), nil)
        piece(context, line((x + 62, y), (x + 62, y - 30)), nil)
        piece(context, box(x - 10, y - 40, 82, 12, 5), Palette.propWood)
        piece(context, box(x - 10, y - 66, 82, 12, 5), Palette.propWood)
    }

    /// More than Pip could carry.
    private func drawBoxes(_ context: GraphicsContext, x: CGFloat) {
        let y = Self.ground
        piece(context, box(x, y - 54, 92, 54, 6), Palette.propWood)
        piece(context, line((x + 46, y - 54), (x + 46, y - 36)), nil)
        piece(context, box(x + 10, y - 100, 72, 46, 6), Palette.propWoodLight)
        piece(context, line((x + 46, y - 100), (x + 46, y - 84)), nil)
        piece(context, box(x + 22, y - 136, 50, 36, 6), Palette.propWood)
    }
}
