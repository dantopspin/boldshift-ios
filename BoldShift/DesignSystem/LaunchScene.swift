import SwiftUI

/// The launch screen, continued inside the app (boards 140 and 141). It matches
/// `LaunchScreen.storyboard` point for point, so iOS hands over without a jump, and then Pip
/// stretches up toward the name once. Opening never waits for it.
struct LaunchScene: View {
    @State private var reaching = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    /// Shared with the storyboard: the name's middle, as a share of the screen's middle.
    private static let nameCenter: CGFloat = 0.52
    /// Growing from the bottom edge keeps Pip's body on the ground.
    private static let reach: CGFloat = 1.035

    var body: some View {
        GeometryReader { geometry in
            ZStack(alignment: .bottom) {
                Image("LaunchSky").resizable().scaledToFill()
                    .frame(width: geometry.size.width, height: geometry.size.height).clipped()
                Image("LaunchHills").resizable().scaledToFit()
                Image("LaunchPip").resizable().scaledToFit()
                    .scaleEffect(reaching ? Self.reach : 1, anchor: .bottom)
                Image("LaunchName")
                    .position(x: geometry.size.width / 2, y: geometry.size.height / 2 * Self.nameCenter)
            }
            .frame(width: geometry.size.width, height: geometry.size.height)
        }
        .ignoresSafeArea()
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Opening BoldShift")
        .task {
            guard !reduceMotion else { return }
            // Most launches are ready before this: then Pip simply doesn't move.
            do {
                try await Task.sleep(for: .seconds(0.25))
                withAnimation(Motion.celebrate) { reaching = true }
                try await Task.sleep(for: .seconds(0.45))
                withAnimation(Motion.smooth) { reaching = false }
            } catch { return }
        }
    }
}
