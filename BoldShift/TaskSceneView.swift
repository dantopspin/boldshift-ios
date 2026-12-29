import SwiftUI

/// The small scene above a step (boards 161 and 169): the land of this part of the climb, one
/// thing that says what kind of step it is, and Pip about to do it. Decoration: the title says it all.
struct TaskSceneView: View {
    let scene: TaskScene
    /// The step's second exercise: another place for the same kind of thing.
    var second = false
    /// 1 to 60: the land changes with the climb, as on the trail.
    let step: Int
    /// The thumb is on the slider: Pip stops chatting and means it.
    var going = false
    /// Only the place, closer up: for the two pictures to choose tomorrow's step from. One Pip per screen.
    var showsPip = true
    @Environment(\.colorScheme) private var colorScheme

    /// The drawing's own size. It's scaled to the width and stands on the lower edge.
    private static let canvas = CGSize(width: 390, height: 372)
    private static let ground: CGFloat = 316
    /// The part around the thing beside Pip.
    private static let closeUp = CGRect(x: 146, y: 0, width: 244, height: 334)
    private static let pip = CGSize(width: 136, height: 136)
    private static let outline = StrokeStyle(lineWidth: 4, lineCap: .round, lineJoin: .round)

    var body: some View {
        GeometryReader { geometry in
            let s = geometry.size.width / (showsPip ? Self.canvas.width : Self.closeUp.width)
            let top = geometry.size.height - (showsPip ? Self.canvas.height : Self.closeUp.maxY) * s
            ZStack(alignment: .topLeading) {
                Canvas { context, size in
                    context.fill(SwiftUI.Path(CGRect(origin: .zero, size: size)), with: .linearGradient(
                        Gradient(colors: [Palette.skyTop, Palette.skyBottom]), startPoint: .zero, endPoint: CGPoint(x: 0, y: size.height)))
                    if colorScheme == .dark { NightSky.draw(in: context, scale: s) }
                    context.translateBy(x: showsPip ? 0 : -Self.closeUp.minX * s, y: top)
                    context.scaleBy(x: s, y: s)
                    drawLand(context)
                    drawThing(context)
                }
                if showsPip {
                    PipView(size: Self.pip.width * s, mood: going ? .determined : mood, part: .whole)
                        .position(x: 130 * s, y: top + (322 - Self.pip.height / 2) * s)
                }
                if let line, !going, showsPip {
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
        case .call, .message: .nervous
        }
    }

    private var line: LocalizedStringKey? {
        switch scene {
        case .ask: "Excuse me…"
        case .talk: "I think…"
        case .decline: "No, thanks"
        case .notice, .speak, .call, .message: nil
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
        guard showsPip else { return }
        // The land runs out into the page: no hard edge above the words.
        let fade = CGRect(x: 0, y: 302, width: 390, height: bottom - 302)
        context.fill(SwiftUI.Path(fade), with: .linearGradient(
            Gradient(stops: [.init(color: Palette.ground.opacity(0), location: 0), .init(color: Palette.ground.opacity(0.7), location: 0.6),
                             .init(color: Palette.ground, location: 1)]),
            startPoint: CGPoint(x: 0, y: fade.minY), endPoint: CGPoint(x: 0, y: fade.maxY)))
        context.fill(SwiftUI.Path(ellipseIn: CGRect(x: 84, y: 315, width: 92, height: 14)), with: .color(Palette.pipOutline.opacity(0.18)))
    }

    private func drawThing(_ context: GraphicsContext) {
        switch (scene, second) {
        case (.notice, true): return drawFlowers(context, x: 246)
        case (.ask, true): return drawHelpPoint(context, x: 290)
        case (.talk, true): return drawTable(context, x: 286)
        case (.speak, true): return drawLectern(context, x: 240)
        case (.decline, true): return drawDoor(context, x: 246)
        default: break
        }
        switch scene {
        case .notice, .talk: drawBench(context, x: 222)
        case .ask: drawStall(context, x: 236)
        case .speak: drawMicrophone(context, x: 290)
        case .decline: drawBoxes(context, x: 240)
        case .call: drawPhone(context, x: 250, symbol: "phone.fill", rings: true)
        case .message: drawPhone(context, x: 262, symbol: "bubble.left.fill", rings: false)
        }
    }

    private func piece(_ context: GraphicsContext, _ path: SwiftUI.Path, _ fill: Color?) {
        if let fill { context.fill(path, with: .color(fill)) }
        context.stroke(path, with: .color(fill == nil ? Palette.propLine : Palette.pipOutline), style: Self.outline)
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

    /// A phone as tall as Pip: right now it is that big.
    private func drawPhone(_ context: GraphicsContext, x: CGFloat, symbol: String, rings: Bool) {
        let y = Self.ground
        piece(context, box(x, y - 128, 72, 128, 14), Palette.pipOutline)
        context.fill(box(x + 7, y - 114, 58, 96, 6), with: .color(Palette.propCream))
        var glyph = context.resolve(Image(systemName: symbol))
        glyph.shading = .color(Palette.propBlue)
        context.draw(glyph, in: CGRect(x: x + 20, y: y - 82, width: 32, height: 32))
        guard rings else { return }
        for (offset, reach) in [(CGFloat(84), CGFloat(13)), (97, 20)] {
            var ring = SwiftUI.Path()
            ring.move(to: CGPoint(x: x + offset, y: y - 103 - reach))
            ring.addQuadCurve(to: CGPoint(x: x + offset, y: y - 103 + reach), control: CGPoint(x: x + offset + reach * 0.8, y: y - 103))
            piece(context, ring, nil)
        }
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

    private func circle(_ x: CGFloat, _ y: CGFloat, _ radius: CGFloat) -> SwiftUI.Path {
        SwiftUI.Path(ellipseIn: CGRect(x: x - radius, y: y - radius, width: radius * 2, height: radius * 2))
    }

    /// Three flowers in a pot.
    private func drawFlowers(_ context: GraphicsContext, x: CGFloat) {
        let y = Self.ground
        for (dx, height, color) in [(CGFloat(20), CGFloat(96), Palette.pipOrange), (44, 128, Palette.pipGlow), (68, 90, Palette.propBlue)] {
            piece(context, line((x + 44, y - 40), (x + dx, y - height)), nil)
            for petal in 0..<5 {
                let angle = CGFloat(petal) / 5 * 2 * .pi - .pi / 2
                piece(context, circle(x + dx + cos(angle) * 11, y - height + sin(angle) * 11, 8), color)
            }
            piece(context, circle(x + dx, y - height, 7), Palette.propCream)
        }
        var pot = SwiftUI.Path()
        pot.addLines([CGPoint(x: x + 8, y: y - 44), CGPoint(x: x + 80, y: y - 44), CGPoint(x: x + 70, y: y), CGPoint(x: x + 18, y: y)])
        pot.closeSubpath()
        piece(context, pot, Palette.propWood)
        piece(context, box(x, y - 56, 88, 16, 5), Palette.propWoodLight)
    }

    /// A post with a round question mark.
    private func drawHelpPoint(_ context: GraphicsContext, x: CGFloat) {
        let y = Self.ground
        piece(context, box(x - 7, y - 84, 14, 84, 5), Palette.propWood)
        piece(context, circle(x, y - 114, 36), Palette.propBlue)
        let mark = context.resolve(Text("?").font(.system(size: 46, weight: .heavy, design: .rounded)).foregroundStyle(Palette.propCream)) // design-lint: ignore -- lettering inside the drawing
        context.draw(mark, at: CGPoint(x: x, y: y - 114))
    }

    /// A small table with two cups.
    private func drawTable(_ context: GraphicsContext, x: CGFloat) {
        let y = Self.ground
        piece(context, line((x, y - 56), (x, y)), nil)
        piece(context, line((x - 24, y), (x + 24, y)), nil)
        for (dx, color) in [(CGFloat(-36), Palette.pipOrange), (12, Palette.propBlue)] {
            piece(context, SwiftUI.Path(ellipseIn: CGRect(x: x + dx + 18, y: y - 90, width: 14, height: 14)), nil)
            piece(context, box(x + dx, y - 96, 24, 28, 6), color)
        }
        piece(context, box(x - 56, y - 68, 112, 14, 7), Palette.propWoodLight)
    }

    /// Somewhere to put the notes.
    private func drawLectern(_ context: GraphicsContext, x: CGFloat) {
        let y = Self.ground
        piece(context, line((x + 66, y - 104), (x + 66, y - 128), (x + 54, y - 138)), nil)
        piece(context, circle(x + 48, y - 142, 9), Palette.pipOrange)
        var body = SwiftUI.Path()
        body.addLines([CGPoint(x: x + 12, y: y - 88), CGPoint(x: x + 84, y: y - 88), CGPoint(x: x + 76, y: y), CGPoint(x: x + 20, y: y)])
        body.closeSubpath()
        piece(context, body, Palette.propWood)
        piece(context, box(x, y - 104, 96, 18, 6), Palette.propWoodLight)
        piece(context, circle(x + 48, y - 46, 13), Palette.propCream)
    }

    /// A door that can stay closed.
    private func drawDoor(_ context: GraphicsContext, x: CGFloat) {
        let y = Self.ground
        piece(context, box(x, y - 148, 88, 148, 8), Palette.propWood)
        piece(context, box(x + 14, y - 58, 60, 44, 5), Palette.propWoodLight)
        piece(context, circle(x + 74, y - 74, 4), Palette.propCream)
        piece(context, line((x + 26, y - 106), (x + 44, y - 128), (x + 62, y - 106)), nil)
        piece(context, box(x + 16, y - 108, 56, 26, 6), Palette.propCream)
        piece(context, line((x + 34, y - 95), (x + 54, y - 95)), nil)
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
