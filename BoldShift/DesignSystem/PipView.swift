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
    var body: some View {
        Group {
            if idle {
                IdlePip(size: size, mood: mood, part: part)
            } else {
                // Static illustrations need neither a timer, scene observers nor
                // a power-state subscription.
                StillPip(mood: mood, part: part)
            }
        }
        .frame(width: size, height: size)
        .background { PipGlow() }
        .accessibilityHidden(true)
    }
}

private struct StillPip: View {
    let mood: PipArt.Mood
    let part: PipArt.Part
    var body: some View {
        PipArt(mood: mood, part: part)
            .rotationEffect(.degrees(mood == .curious ? -9 : mood == .listening ? 6 : 0), anchor: .bottom)
    }
}

private struct IdlePip: View {
    let size: CGFloat
    let mood: PipArt.Mood
    let part: PipArt.Part
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.scenePhase) private var scenePhase
    @State private var visible = false
    /// When this spell of movement began; nil while Pip is still. Pip breathes for one full
    /// cycle, then rests, so an open screen isn't redrawn 30 times a second for good.
    @State private var movingSince: Date?
    /// Eleven whole 2.6 s breaths, so stopping never jumps.
    private static let cycle: TimeInterval = 28.6
    @State private var lowPower = ProcessInfo.processInfo.isLowPowerModeEnabled

    var body: some View {
        let mayMove = visible && scenePhase == .active && !reduceMotion && !lowPower && mood != .resting
        // Time-driven idle motion: it never animates layout, so Pip stays put in
        // scroll views and sheets. Paused (static) when it shouldn't move.
        TimelineView(.animation(minimumInterval: 1 / 30, paused: movingSince == nil)) { context in
            let t = movingSince.map { min(max(0, context.date.timeIntervalSince($0)), Self.cycle) } ?? 0
            let bob = (1 - cos(t * 2 * .pi / 2.6)) / 2
            StillPip(mood: mood, part: part)
                .offset(y: -size * 0.04 * bob)
        }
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
