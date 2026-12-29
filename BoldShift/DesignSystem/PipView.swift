import SwiftUI

/// Pip as drawn in the final mockups (DESIGN.md 7): a gold flame with arms, feet,
/// a face and an optional glow. Geometry is the mockup's, on a 68 × 68 unit box
/// centred on x = 0 and spanning y −58…10, so every surface draws the same Pip.
struct PipView: View {
    typealias Mood = PipArt.Mood
    /// Width and height of the whole box, glow included.
    var size: CGFloat
    var mood: Mood = .happy
    var glow = true
    /// Opt in only on the uncovered main trail and welcome moment. All other
    /// poses (including cards, sheets and illustrations) are static by default.
    var idle = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.scenePhase) private var scenePhase
    @State private var visible = false
    /// When this spell of movement began; nil while Pip is still. Pip breathes for one full
    /// cycle, then rests, so an open screen isn't redrawn 30 times a second for good.
    @State private var movingSince: Date?
    /// Both rhythms (2.2 s and 2.6 s) are back at zero here, so stopping never jumps.
    private static let cycle: TimeInterval = 28.6
    @State private var lowPower = ProcessInfo.processInfo.isLowPowerModeEnabled

    var body: some View {
        let mayMove = idle && visible && scenePhase == .active && !reduceMotion && !lowPower && mood != .resting
        // Time-driven idle motion: it never animates layout, so Pip stays put in
        // scroll views and sheets. Paused (static) when it shouldn't move.
        TimelineView(.animation(minimumInterval: 1 / 30, paused: movingSince == nil)) { context in
            let t = movingSince.map { min(max(0, context.date.timeIntervalSince($0)), Self.cycle) } ?? 0
            let pulse = (1 - cos(t * 2 * .pi / 2.2)) / 2
            let bob = (1 - cos(t * 2 * .pi / 2.6)) / 2
            ZStack {
                if glow && mood != .resting {
                    Circle()
                        .fill(RadialGradient(colors: [Palette.pipGlow.opacity(0.75), Palette.pipGlow.opacity(0)],
                                             center: .center, startRadius: 0, endRadius: size / 2))
                        .scaleEffect(1 + 0.08 * pulse)
                        .opacity(0.75 + 0.25 * pulse)
                }
                PipArt(mood: mood)
                    .rotationEffect(.degrees(mood == .curious ? -9 : mood == .listening ? 6 : 0), anchor: .bottom)
                    .offset(y: -size * 0.04 * bob)
            }
        }
        .frame(width: size, height: size)
        // Pip is the brand's companion, drawn beside text that carries the meaning.
        .accessibilityHidden(true)
        .task(id: mayMove) {
            guard mayMove else { movingSince = nil; return }
            movingSince = .now
            do { try await Task.sleep(for: .seconds(Self.cycle)) } catch { return }
            movingSince = nil
        }
        .onAppear { visible = true }
        .onDisappear { visible = false }
        .onReceive(NotificationCenter.default.publisher(for: .NSProcessInfoPowerStateDidChange)) { _ in
            lowPower = ProcessInfo.processInfo.isLowPowerModeEnabled
        }
    }
}
