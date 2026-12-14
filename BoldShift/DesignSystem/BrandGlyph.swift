import SwiftUI

/// Original rounded duotone brand marks. Use SF Symbols for system actions.
/// All geometry is normalized to a shared 24-unit canvas.
struct BrandGlyph: View {
    enum Kind { case camp, summit, practice, spark }
    let kind: Kind
    var size: CGFloat = Metrics.brandGlyph
    var body: some View {
        Canvas { context, bounds in
            let unit = min(bounds.width, bounds.height) / 24
            let offset = CGPoint(x: (bounds.width - 24 * unit) / 2,
                                 y: (bounds.height - 24 * unit) / 2)
            func point(_ x: CGFloat, _ y: CGFloat) -> CGPoint {
                CGPoint(x: offset.x + x * unit, y: offset.y + y * unit)
            }
            func line(_ points: [(CGFloat, CGFloat)], closed: Bool = false, fill: Color? = nil) {
                guard let first = points.first else { return }
                var path = SwiftUI.Path()
                path.move(to: point(first.0, first.1))
                for (x,y) in points.dropFirst() { path.addLine(to: point(x,y)) }
                if closed { path.closeSubpath() }
                if let fill { context.fill(path, with: .color(fill)) }
                context.stroke(path, with: .color(Palette.goldText),
                               style: StrokeStyle(lineWidth: unit * 1.7, lineCap: .round, lineJoin: .round))
            }
            switch kind {
            case .camp:
                line([(3,19),(12,5),(21,19)], closed: true, fill: Palette.goldTint)
                line([(8,19),(12,12),(16,19)])
                line([(12,5),(12,2.5),(17,4),(12,5)])
            case .summit:
                line([(2.5,20),(12,6),(21.5,20)], closed: true, fill: Palette.goldTint)
                line([(12,6),(12,2.5),(18,4.2),(12,6)])
                line([(8,12),(12,15),(15.5,11)])
            case .practice:
                line([(5,4),(19,4),(19,15),(12,15),(7,20),(7,15),(5,15)],
                     closed: true, fill: Palette.goldTint)
                line([(8.5,8),(15.5,8)])
                line([(8.5,11.5),(13,11.5)])
            case .spark:
                var shape = SwiftUI.Path()
                shape.move(to: point(12,2.5))
                shape.addQuadCurve(to: point(20,15), control: point(22,12))
                shape.addQuadCurve(to: point(12,21), control: point(20,21))
                shape.addQuadCurve(to: point(4,15), control: point(4,21))
                shape.addQuadCurve(to: point(12,2.5), control: point(2,12))
                shape.closeSubpath()
                context.fill(shape, with: .linearGradient(Gradient(colors: [Palette.pipLight, Palette.pipMid, Palette.pipShade]),
                    startPoint: point(18,4), endPoint: point(5,21)))
                // A soft upper-right highlight, small cheek marks and smile
                // use the same normalized geometry in every Pip surface.
                let highlight = CGRect(origin: point(13,6), size: CGSize(width: unit * 3.4, height: unit * 5))
                context.fill(SwiftUI.Path(ellipseIn: highlight), with: .color(Palette.pipHighlight.opacity(0.65)))
                for x in [9.5,14.5] as [CGFloat] {
                    let origin = point(x - 0.8, 13)
                    context.fill(SwiftUI.Path(ellipseIn: CGRect(origin: origin,
                        size: CGSize(width: unit * 1.6, height: unit * 2.1))), with: .color(Palette.onGold))
                }
                for x in [7.2,16.8] as [CGFloat] {
                    let cheek = CGRect(origin: point(x - 0.9, 16), size: CGSize(width: unit * 1.8, height: unit))
                    context.fill(SwiftUI.Path(ellipseIn: cheek), with: .color(Palette.pipBlush))
                }
                var smile = SwiftUI.Path()
                smile.move(to: point(10.8,16.4))
                smile.addQuadCurve(to: point(13.2,16.4), control: point(12,17.8))
                context.stroke(smile, with: .color(Palette.onGold), style: StrokeStyle(lineWidth: unit * 0.65, lineCap: .round))
            }
        }
        .frame(width: size, height: size)
        .accessibilityHidden(true)
    }
}
