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

/// The mockups' grey secondary button, full width in its row.
struct SecondaryFillStyle: ButtonStyle {
    var fill: Color = Palette.cardMuted
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .typography(.button)
            .multilineTextAlignment(.center)
            .foregroundStyle(Palette.ink)
            .padding(.horizontal, Metrics.small)
            .frame(maxWidth: .infinity, minHeight: 48)
            .background(fill, in: RoundedRectangle(cornerRadius: Metrics.buttonRadius))
            .scaleEffect(configuration.isPressed && !reduceMotion ? Metrics.pressedScale : 1)
            .animation(reduceMotion ? nil : (configuration.isPressed ? Motion.touchDown : Motion.release), value: configuration.isPressed)
    }
}

/// The mockups' primary button in the path colour, with its 4 pt lip.
struct PrimaryFillStyle: ButtonStyle {
    let path: Path
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .typography(.button)
            .multilineTextAlignment(.center)
            .foregroundStyle(Palette.onAction)
            .padding(.horizontal, Metrics.small)
            .frame(maxWidth: .infinity, minHeight: 48)
            .background(Palette.action(for: path), in: RoundedRectangle(cornerRadius: Metrics.buttonRadius))
            .background(alignment: .bottom) {
                RoundedRectangle(cornerRadius: Metrics.buttonRadius)
                    .fill(Palette.actionDeep(for: path)).offset(y: Metrics.buttonLip)
            }
            .padding(.bottom, Metrics.buttonLip)
            .scaleEffect(configuration.isPressed && !reduceMotion ? Metrics.pressedScale : 1)
            .animation(reduceMotion ? nil : (configuration.isPressed ? Motion.touchDown : Motion.release), value: configuration.isPressed)
            .haptic(.impact(weight: .light), trigger: configuration.isPressed) { _, pressed in pressed }
    }
}

extension Array {
    subscript(safe index: Int) -> Element? { indices.contains(index) ? self[index] : nil }
}
