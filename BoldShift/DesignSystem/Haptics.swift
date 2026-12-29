import SwiftUI
/// What a touch feels like, by moment (DESIGN.md §8.5). Changing page is always silent.
extension SensoryFeedback {
    static var press: SensoryFeedback { .impact(weight: .light) }
    static var choose: SensoryFeedback { .selection }
    /// A hold or a slide that means it.
    static var commit: SensoryFeedback { .impact(weight: .medium) }
    static var finish: SensoryFeedback { .success }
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
