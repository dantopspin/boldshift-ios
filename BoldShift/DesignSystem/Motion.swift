import SwiftUI
enum Motion {
    static let touchDown = Animation.spring(duration: 0.10, bounce: 0)
    static let release = Animation.spring(duration: 0.16, bounce: 0)
    static let snappy = Animation.spring(duration: 0.22, bounce: 0)
    static let smooth = Animation.spring(duration: 0.30, bounce: 0)
    static let camera = Animation.spring(duration: 0.60, bounce: 0)
    static let celebrate = Animation.spring(duration: 0.50, bounce: 0.15)
    /// Reduce Motion replacement for camera moves: opacity only, 0.2 s (DESIGN.md §8.4).
    static let crossFade = Animation.spring(duration: 0.20, bounce: 0)
    /// Pip's idle glow pulse and gentle bob (DESIGN.md 8.2). Never used under Reduce Motion.
    static let pipPulse = Animation.easeInOut(duration: 1.1)
    static let pipHop = Animation.easeInOut(duration: 1.3)
}
