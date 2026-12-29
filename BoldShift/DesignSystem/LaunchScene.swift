import SwiftUI

/// The launch screen, continued inside the app (boards 115 and 116). It matches
/// `LaunchScreen.storyboard` point for point, so iOS hands over without a jump, and then Pip
/// hops once. Opening never waits for it.
struct LaunchScene: View {
    /// Still, as in the storyboard, then up, then standing.
    enum Pose { case still, up, standing }
    @State private var pose = Pose.still
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    /// Shared with the storyboard: distances from the middle of the screen.
    static let pipCenter: CGFloat = -45
    static let nameCenter: CGFloat = 126
    static let faceSide: CGFloat = 230
    /// The whole Pip at the face's scale, moved so its body stays where the face was.
    private static let wholeSide = faceSide / 178 * 217.4
    private static let wholeDrop = faceSide / 178 * 17.7

    var body: some View {
        ZStack {
            Image("LaunchSky").resizable()
            VStack(spacing: 0) {
                Spacer(minLength: 0)
                Image("LaunchHills").resizable().aspectRatio(contentMode: .fit)
            }
            Ellipse().fill(Palette.pipOutline.opacity(pose == .up ? 0.14 : 0))
                .frame(width: 92, height: 12)
                .offset(y: 77)
            Group {
                if pose == .still {
                    PipArt(part: .face).frame(width: Self.faceSide, height: Self.faceSide)
                } else {
                    PipArt(mood: pose == .up ? .celebrating : .happy, part: .whole)
                        .frame(width: Self.wholeSide, height: Self.wholeSide)
                        .offset(y: Self.wholeDrop - (pose == .up ? 35 : 0))
                }
            }
            .offset(y: Self.pipCenter)
            Image("LaunchName").offset(y: Self.nameCenter)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .ignoresSafeArea()
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Opening BoldShift")
        .task {
            guard !reduceMotion else { return }
            // Most launches are ready before this: then Pip simply doesn't hop.
            do {
                try await Task.sleep(for: .seconds(0.25))
                withAnimation(Motion.celebrate) { pose = .up }
                try await Task.sleep(for: .seconds(0.45))
                withAnimation(Motion.smooth) { pose = .standing }
            } catch { return }
        }
    }
}
