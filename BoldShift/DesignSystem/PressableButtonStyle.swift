import SwiftUI
struct PressableButtonStyle: ButtonStyle {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.isEnabled) private var enabled
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .animation(reduceMotion ? nil : (configuration.isPressed ? Motion.touchDown : Motion.release)) { content in
                content
                    .scaleEffect(configuration.isPressed && enabled && !reduceMotion ? Metrics.pressedScale : 1)
                    .opacity(configuration.isPressed && enabled && reduceMotion ? 0.85 : 1)
            }
            .haptic(.impact(weight: .light), trigger: configuration.isPressed) { _, pressed in
                pressed && enabled
            }
    }
}
