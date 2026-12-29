import SwiftUI
import CoreHaptics
import UIKit
/// What a touch feels like, by moment (DESIGN.md §8.5). Changing page is always silent.
extension SensoryFeedback {
    static var press: SensoryFeedback { .impact(weight: .light) }
    static var choose: SensoryFeedback { .selection }
    /// A hold or a slide that means it.
    static var commit: SensoryFeedback { .impact(weight: .medium) }
    static var finish: SensoryFeedback { .success }
    /// The taps under a hold, each a little firmer than the last. `step` counts from 1 to 5.
    static func rising(_ step: Int) -> SensoryFeedback { .impact(flexibility: .soft, intensity: 0.25 + 0.12 * Double(min(step, 5))) }
    /// After a step that felt too hard.
    static var finishSoftly: SensoryFeedback { .impact(flexibility: .soft, intensity: 0.7) }
}
extension EnvironmentValues {
    @Entry var hapticsEnabled = true
}
private struct HapticModifier<Trigger: Equatable>: ViewModifier {
    @Environment(\.hapticsEnabled) private var enabled
    let feedback: SensoryFeedback
    let trigger: Trigger
    let condition: (Trigger, Trigger) -> Bool
    func body(content: Content) -> some View {
        content.sensoryFeedback(feedback, trigger: trigger) { old, new in
            enabled && condition(old, new)
        }
    }
}
extension View {
    func haptic<Trigger: Equatable>(_ feedback: SensoryFeedback, trigger: Trigger,
                                  condition: @escaping (Trigger, Trigger) -> Bool = { _, _ in true }) -> some View {
        modifier(HapticModifier(feedback: feedback, trigger: trigger, condition: condition))
    }
}

// MARK: - Earned milestones

/// Native Core Haptics only for an earned moment. Regular controls continue
/// using SensoryFeedback, avoiding a dedicated engine for every tap.
enum SignatureHaptic {
    case spark, camp, summit

    fileprivate var pulses: [(time: Double, intensity: Float, sharpness: Float)] {
        switch self {
        case .spark: [(0, 0.42, 0.26), (0.095, 0.64, 0.38)]
        case .camp: [(0, 0.42, 0.28), (0.13, 0.60, 0.39), (0.29, 0.78, 0.54)]
        case .summit: [(0, 0.44, 0.27), (0.13, 0.60, 0.37), (0.27, 0.77, 0.55), (0.45, 0.90, 0.64)]
        }
    }
}

@MainActor private final class SignatureHapticPlayer {
    private var engine: CHHapticEngine?
    private var player: (any CHHapticPatternPlayer)?

    func play(_ cue: SignatureHaptic) {
        guard CHHapticEngine.capabilitiesForHardware().supportsHaptics else {
            UINotificationFeedbackGenerator().notificationOccurred(.success)
            return
        }
        do {
            // Cancel a previous pattern rather than layering two rewards.
            try player?.stop(atTime: CHHapticTimeImmediate)
            if engine == nil {
                let created = try CHHapticEngine()
                created.playsHapticsOnly = true
                created.isAutoShutdownEnabled = true
                engine = created
            }
            guard let engine else { return }
            // Explicit start also handles an engine stopped by iOS while idle.
            try engine.start()
            let events = cue.pulses.map { pulse in
                CHHapticEvent(eventType: .hapticTransient, parameters: [
                    CHHapticEventParameter(parameterID: .hapticIntensity, value: pulse.intensity),
                    CHHapticEventParameter(parameterID: .hapticSharpness, value: pulse.sharpness)
                ], relativeTime: pulse.time)
            }
            let pattern = try CHHapticPattern(events: events, parameters: [])
            let next = try engine.makePlayer(with: pattern)
            try next.start(atTime: CHHapticTimeImmediate)
            player = next
        } catch {
            stop()
            UINotificationFeedbackGenerator().notificationOccurred(.success)
        }
    }

    func stop() {
        try? player?.stop(atTime: CHHapticTimeImmediate)
        player = nil
        engine?.stop(completionHandler: nil)
        engine = nil
    }
}

@MainActor private struct SignatureHapticModifier<Trigger: Equatable>: ViewModifier {
    @Environment(\.hapticsEnabled) private var enabled
    @Environment(\.scenePhase) private var scenePhase
    @State private var player = SignatureHapticPlayer()
    let cue: SignatureHaptic
    let trigger: Trigger
    let condition: (Trigger, Trigger) -> Bool

    func body(content: Content) -> some View {
        content
            .onChange(of: trigger) { old, new in
                guard enabled, scenePhase == .active, condition(old, new) else { return }
                player.play(cue)
            }
            .onChange(of: enabled) { _, on in if !on { player.stop() } }
            .onChange(of: scenePhase) { _, phase in if phase != .active { player.stop() } }
            .onDisappear { player.stop() }
    }
}

extension View {
    /// Called only after a confirmed durable step or a deliberate replay of an
    /// earned summit. No haptic on a failed save, initial render, or background.
    @MainActor func signatureHaptic<Trigger: Equatable>(_ cue: SignatureHaptic, trigger: Trigger,
                                              condition: @escaping (Trigger, Trigger) -> Bool) -> some View {
        modifier(SignatureHapticModifier(cue: cue, trigger: trigger, condition: condition))
    }
}
