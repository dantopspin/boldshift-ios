import SwiftUI

/// Pip in a square box, standing on its lower edge, with its quiet idle movement.
struct PipView: View {
    typealias Mood = PipArt.Mood
    /// Width and height of the whole box.
    var size: CGFloat
    var mood: Mood = .happy
    /// `.whole` keeps the arms and shoes even when small, as on the trail.
    var part = PipArt.Part.fitting
    /// Opt in only on the uncovered main trail and welcome moment. All other
    /// poses (including cards, sheets and illustrations) are static by default.
    var idle = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.colorScheme) private var colorScheme
    @State private var visible = false
    /// When this spell of movement began; nil while Pip is still. Pip breathes for one full
    /// cycle, then rests, so an open screen isn't redrawn 30 times a second for good.
    @State private var movingSince: Date?
    /// Eleven whole 2.6 s breaths, so stopping never jumps.
    private static let cycle: TimeInterval = 28.6
    @State private var lowPower = ProcessInfo.processInfo.isLowPowerModeEnabled

    var body: some View {
        let mayMove = idle && visible && scenePhase == .active && !reduceMotion && !lowPower && mood != .resting
        // Time-driven idle motion: it never animates layout, so Pip stays put in
        // scroll views and sheets. Paused (static) when it shouldn't move.
        TimelineView(.animation(minimumInterval: 1 / 30, paused: movingSince == nil)) { context in
            let t = movingSince.map { min(max(0, context.date.timeIntervalSince($0)), Self.cycle) } ?? 0
            let bob = (1 - cos(t * 2 * .pi / 2.6)) / 2
            PipArt(mood: mood, part: part)
                .rotationEffect(.degrees(mood == .curious ? -9 : mood == .listening ? 6 : 0), anchor: .bottom)
                .offset(y: -size * 0.04 * bob)
        }
        .frame(width: size, height: size)
        // At night Pip lights up what is around, so the dark outline doesn't sink into the page.
        .background {
            if colorScheme == .dark {
                // Eased, so the light has no edge.
                RadialGradient(stops: [.init(color: Palette.pipGlow.opacity(0.32), location: 0.2), .init(color: Palette.pipGlow.opacity(0.16), location: 0.48),
                                       .init(color: Palette.pipGlow.opacity(0.05), location: 0.75), .init(color: Palette.pipGlow.opacity(0), location: 1)],
                               center: .center, startRadius: 0, endRadius: size * 0.72)
                    .frame(width: size * 1.44, height: size * 1.44)
            }
        }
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
