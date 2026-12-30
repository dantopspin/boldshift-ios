import SwiftUI

/// Small things from the climb, drawn with Pip's outline on a 40-unit grid (boards 250, 253).
/// They say what a line is about. A tick is only for something chosen or done.
struct ClimbPicture: View {
    enum Kind { case summit, camp, journal, flag, days, own, paths }
    let kind: Kind

    var body: some View {
        Canvas { context, bounds in
            let unit = min(bounds.width, bounds.height) / 40
            context.scaleBy(x: unit, y: unit)
            let line = StrokeStyle(lineWidth: 2.4, lineCap: .round, lineJoin: .round)
            func draw(_ path: SwiftUI.Path, fill: Color? = nil) {
                if let fill { context.fill(path, with: .color(fill)) }
                context.stroke(path, with: .color(Palette.pole), style: line)
            }
            func shape(_ points: [(CGFloat, CGFloat)], closed: Bool = true) -> SwiftUI.Path {
                SwiftUI.Path { path in
                    path.addLines(points.map { CGPoint(x: $0.0, y: $0.1) })
                    if closed { path.closeSubpath() }
                }
            }
            func box(_ x: CGFloat, _ y: CGFloat, _ width: CGFloat, _ height: CGFloat, _ radius: CGFloat) -> SwiftUI.Path {
                SwiftUI.Path(roundedRect: CGRect(x: x, y: y, width: width, height: height), cornerRadius: radius)
            }
            func spark(_ x: CGFloat, _ y: CGFloat, _ r: CGFloat) -> SwiftUI.Path {
                let n = r * 0.3
                return shape([(x, y - r), (x + n, y - n), (x + r, y), (x + n, y + n),
                              (x, y + r), (x - n, y + n), (x - r, y), (x - n, y - n)])
            }
            switch kind {
            case .summit:
                draw(shape([(4, 35), (20, 12), (36, 35)]), fill: Palette.propBlue)
                draw(shape([(14, 20.5), (20, 12), (26, 20.5), (22.5, 23), (20, 20.5), (17, 23)]), fill: Palette.snow)
                draw(shape([(20, 12), (20, 3), (29, 6), (20, 9.5)], closed: false), fill: Palette.gold)
            case .camp:
                draw(shape([(4, 34), (20, 9), (36, 34)]), fill: Palette.gold)
                draw(shape([(13.5, 34), (20, 20), (26.5, 34)]), fill: Palette.propCream)
                draw(shape([(17.5, 5), (20, 9), (22.5, 5)], closed: false))
            case .journal:
                draw(box(7, 5, 26, 30, 4), fill: Palette.pipOrange)
                draw(shape([(13.5, 5), (13.5, 35)], closed: false))
                context.fill(spark(23.5, 18, 6.5), with: .color(Palette.snow))
            case .flag:
                draw(shape([(11, 6), (32, 13), (11, 20)]), fill: Palette.gold)
                draw(shape([(11, 36), (11, 4)], closed: false))
                draw(shape([(5, 36), (19, 36)], closed: false))
            case .days:
                draw(box(5, 8, 30, 27, 4), fill: Palette.propCream)
                draw(shape([(5, 16), (35, 16)], closed: false))
                draw(shape([(13, 4), (13, 11)], closed: false))
                draw(shape([(27, 4), (27, 11)], closed: false))
                context.fill(spark(20, 25.5, 7), with: .color(Palette.gold))
            case .own:
                draw(shape([(6, 34), (8.5, 25), (27, 6.5), (33.5, 13), (15, 31.5)]), fill: Palette.gold)
                draw(shape([(6, 34), (8.5, 25), (15, 31.5)]), fill: Palette.propCream)
                draw(shape([(22.5, 11), (29, 17.5)], closed: false))
            case .paths:
                draw(shape([(20, 36), (20, 4)], closed: false))
                draw(shape([(9, 6), (28, 6), (34, 11), (28, 16), (9, 16)]), fill: Palette.propBlue)
                draw(shape([(31, 19), (12, 19), (6, 24), (12, 29), (31, 29)]), fill: Palette.propWoodLight)
            }
        }
        .frame(width: Metrics.climbPicture, height: Metrics.climbPicture)
        .accessibilityHidden(true)
    }
}
