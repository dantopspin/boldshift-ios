import SwiftUI

/// The colours Pip's drawing names; each is one `Palette` token.
enum PipInk {
    case ink, outline, air, body, orange, white, sweat, curtain, fold

    var color: Color {
        switch self {
        case .ink: Palette.pipInk
        case .outline: Palette.pipOutline
        case .air: Palette.pipAir
        case .body: Palette.pipBody
        case .orange: Palette.pipOrange
        case .white: Palette.pipWhite
        case .sweat: Palette.pipSweat
        case .curtain: Palette.pipCurtain
        case .fold: Palette.pipCurtainFold
        }
    }
}

/// One drawn pose: shapes from back to front on a page of its own size. `PipPoses.swift` lists them all.
struct PipPose: Sendable {
    struct Layer: Sendable {
        let path: SwiftUI.Path
        let fill: PipInk?
        let stroke: PipInk?
        let width: CGFloat
        let opacity: Double
        let clip: SwiftUI.Path?

        init(_ path: String, fill: PipInk? = nil, stroke: PipInk? = nil, width: CGFloat = 0, opacity: Double = 1, clip: String? = nil) {
            self.path = Self.parse(path)
            self.fill = fill
            self.stroke = stroke
            self.width = width
            self.opacity = opacity
            self.clip = clip.map(Self.parse)
        }

        /// Only what `draw_pip.py` writes: absolute M, L, C and Z.
        private static func parse(_ text: String) -> SwiftUI.Path {
            var path = SwiftUI.Path()
            var rest = Substring(text)
            while let command = rest.popFirst() {
                let end = rest.firstIndex(where: \.isLetter) ?? rest.endIndex
                let n = rest[..<end].split(separator: " ").compactMap { Double($0) }
                rest = rest[end...]
                func point(_ i: Int) -> CGPoint { CGPoint(x: n[i], y: n[i + 1]) }
                switch (command, n.count) {
                case ("M", 2): path.move(to: point(0))
                case ("L", 2): path.addLine(to: point(0))
                case ("C", 6): path.addCurve(to: point(4), control1: point(0), control2: point(2))
                case ("Z", 0): path.closeSubpath()
                default: assertionFailure("Unreadable Pip path: \(command) with \(n.count) numbers")
                }
            }
            return path
        }
    }

    let page: CGRect
    let layers: [Layer]

    init(x: CGFloat, y: CGFloat, width: CGFloat, height: CGFloat, layers: [Layer]) {
        page = CGRect(x: x, y: y, width: width, height: height)
        self.layers = layers
    }
}

/// Pip, drawn: a yellow flame with a loose outline, big eyes and orange shoes (DESIGN.md 7).
struct PipArt: View {
    /// The six faces the rehearsal engine names, the everyday happy one, and what a page can ask for.
    enum Mood {
        case happy, welcoming, curious, listening, encouraging, celebrating, resting
        /// Before something hard, going anyway, and after something harder than expected.
        case nervous, determined, relieved
        /// Whole scenes, for the top of a page: behind the curtain, and at the microphone.
        case hiding, speaking
    }
    var mood: Mood = .happy
    /// How much of Pip to draw. When fitting, small Pips are only a face, which stays readable.
    enum Part { case fitting, face, whole }
    var part = Part.fitting
    /// One colour with the face cut out, for tinted Home Screens and the Lock Screen,
    /// where iOS keeps only the shape.
    var silhouette = false

    /// Under these, a face, then only dots and a smile.
    private static let bodyFrom: CGFloat = 76
    private static let faceFrom: CGFloat = 48

    private func pose(side: CGFloat) -> PipPose {
        if silhouette || (part == .fitting && side < Self.faceFrom) { return .mini }
        let face = part == .face || (part == .fitting && side < Self.bodyFrom)
        return switch mood {
        case .happy, .welcoming, .curious, .listening, .encouraging: face ? .happyFace : .happy
        case .celebrating: face ? .proudFace : .proud
        case .resting: face ? .sleepyFace : .sleepy
        case .nervous: face ? .nervousFace : .nervous
        case .determined: face ? .determinedFace : .determined
        case .relieved: face ? .relievedFace : .relieved
        case .hiding: face ? .nervousFace : .curtain
        case .speaking: face ? .nervousFace : .microphone
        }
    }

    var body: some View {
        Canvas { context, bounds in
            let pose = pose(side: min(bounds.width, bounds.height))
            let scale = min(bounds.width / pose.page.width, bounds.height / pose.page.height)
            context.translateBy(x: (bounds.width - pose.page.width * scale) / 2, y: (bounds.height - pose.page.height * scale) / 2)
            context.scaleBy(x: scale, y: scale)
            context.translateBy(x: -pose.page.minX, y: -pose.page.minY)
            for (index, layer) in pose.layers.enumerated() {
                var context = context
                // The first layer of `mini` is the body; the face after it is cut out.
                if silhouette && index > 0 { context.blendMode = .destinationOut }
                if let clip = layer.clip { context.clip(to: clip) }
                context.opacity = layer.opacity
                if let fill = layer.fill {
                    context.fill(layer.path, with: .color(silhouette ? Palette.pipWhite : fill.color))
                }
                if let stroke = layer.stroke {
                    context.stroke(layer.path, with: .color(silhouette ? Palette.pipWhite : stroke.color),
                                   style: StrokeStyle(lineWidth: layer.width, lineCap: .round, lineJoin: .round))
                }
            }
        }
    }
}

/// At night Pip lights up what is around, so the dark outline doesn't sink into the page.
/// Goes behind Pip, and is nothing by day.
struct PipGlow: View {
    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        if colorScheme == .dark {
            GeometryReader { geometry in
                let side = min(geometry.size.width, geometry.size.height)
                // Eased, so the light has no edge.
                RadialGradient(stops: [.init(color: Palette.pipGlow.opacity(0.32), location: 0.2), .init(color: Palette.pipGlow.opacity(0.16), location: 0.48),
                                       .init(color: Palette.pipGlow.opacity(0.05), location: 0.75), .init(color: Palette.pipGlow.opacity(0), location: 1)],
                               center: .center, startRadius: 0, endRadius: side * 0.72)
                    .frame(width: side * 1.44, height: side * 1.44)
                    .position(x: geometry.size.width / 2, y: geometry.size.height / 2)
            }
        }
    }
}
