import SwiftUI

/// The launch screen, continued inside the app (boards 140 and 141). It matches
/// `LaunchScreen.storyboard` point for point, so iOS hands over without a jump, and then Pip
/// stretches up toward the name once. `RootView` keeps it up for `Motion.launchHold` (board 259).
struct LaunchScene: View {
    @State private var reaching = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    /// Shared with the storyboard: the name's middle, as a share of the screen's middle.
    private static let nameCenter: CGFloat = 0.52
    /// Growing from the bottom edge keeps Pip's body on the ground.
    private static let reach: CGFloat = 1.08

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
            // A beat as the still picture iOS showed, then up, and Pip stays up while it fades.
            do { try await Task.sleep(for: .seconds(0.25)) } catch { return }
            withAnimation(Motion.celebrate) { reaching = true }
        }
    }
}
