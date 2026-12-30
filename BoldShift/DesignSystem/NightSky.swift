import SwiftUI

/// A few still stars, the same ones in every scene (board 136). They never twinkle.
enum NightSky {
    /// On a page 390 wide, all in its upper part.
    private static let stars: [(x: CGFloat, y: CGFloat, radius: CGFloat, opacity: Double)] = [
        (34, 150, 1.3, 0.7), (88, 196, 1, 0.5), (120, 142, 1.2, 0.6), (150, 52, 1, 0.4), (238, 128, 1, 0.5),
        (262, 40, 1.3, 0.6), (330, 70, 1.1, 0.6), (366, 128, 1.3, 0.7), (356, 24, 1, 0.5), (60, 24, 1.1, 0.5)
    ]

    /// `origin` is where the 390 pt page starts, `scale` its size on screen.
    static func draw(in context: GraphicsContext, origin: CGPoint = .zero, scale: CGFloat) {
        for star in stars {
            let r = star.radius * scale
            context.fill(SwiftUI.Path(ellipseIn: CGRect(x: origin.x + star.x * scale - r, y: origin.y + star.y * scale - r, width: r * 2, height: r * 2)),
                         with: .color(Palette.star.opacity(star.opacity)))
        }
    }
}
