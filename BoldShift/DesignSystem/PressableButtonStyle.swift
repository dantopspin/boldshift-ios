import SwiftUI
/// Shared feedback for native Button actions. The action still commits on
/// release; only the pressed surface changes, and disabled controls stay inert.
private struct PressFeedback: ViewModifier {
    let pressed: Bool
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.isEnabled) private var enabled

    func body(content: Content) -> some View {
        let active = pressed && enabled
        content
            .animation(reduceMotion ? nil : (active ? Motion.touchDown : Motion.release)) { surface in
                surface
                    .scaleEffect(active && !reduceMotion ? Metrics.pressedScale : 1)
                    .opacity(active && reduceMotion ? Metrics.pressedOpacity : 1)
            }
            .haptic(.press, trigger: active) { _, down in down }
    }
}

struct PressableButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        // The whole label takes the tap. Without this, blank space inside a row ignores it.
        configuration.label.contentShape(Rectangle()).modifier(PressFeedback(pressed: configuration.isPressed))
    }
}

/// The mockups' grey secondary button, full width in its row.
struct SecondaryFillStyle: ButtonStyle {
    @Environment(\.isEnabled) private var enabled
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .typography(.button)
            .multilineTextAlignment(.center)
            .foregroundStyle(enabled ? Palette.ink : Palette.inkSecondary)
            .padding(.horizontal, Inset.chip)
            .frame(maxWidth: .infinity, minHeight: 48)
            .background(Palette.control, in: RoundedRectangle(cornerRadius: Metrics.buttonRadius))
            .modifier(PressFeedback(pressed: configuration.isPressed))
    }
}

/// The mockups' primary button in the path colour, with its 4 pt lip.
struct PrimaryFillStyle: ButtonStyle {
    let path: Path
    func makeBody(configuration: Configuration) -> some View {
        configuration.label.modifier(PrimaryFill(path: path, pressed: configuration.isPressed))
    }
}

/// How the primary button looks, for the one that is held instead of tapped.
struct PrimaryFill: ViewModifier {
    let path: Path
    let pressed: Bool
    @Environment(\.isEnabled) private var enabled
    func body(content: Content) -> some View {
        content
            .typography(.button)
            .multilineTextAlignment(.center)
            .foregroundStyle(enabled ? Palette.onAction : Palette.inkSecondary)
            .padding(.horizontal, Inset.chip)
            .frame(maxWidth: .infinity, minHeight: 48)
            .background(enabled ? Palette.action(for: path) : Palette.control, in: RoundedRectangle(cornerRadius: Metrics.buttonRadius))
            .background(alignment: .bottom) {
                RoundedRectangle(cornerRadius: Metrics.buttonRadius)
                    .fill(enabled ? Palette.actionDeep(for: path) : Palette.hairline).offset(y: Metrics.buttonLip)
            }
            .padding(.bottom, Metrics.buttonLip)
            .modifier(PressFeedback(pressed: pressed))
    }
}

extension Array {
    subscript(safe index: Int) -> Element? { indices.contains(index) ? self[index] : nil }
}

/// A secondary action beside another one, under the page's one big button.
struct SideButton: View {
    let title: LocalizedStringKey
    let symbol: String
    let action: () -> Void
    var body: some View {
        Button(action: action) {
            HStack(spacing: Space.close) {
                Image(systemName: symbol).font(.subheadline.weight(.bold)).accessibilityHidden(true)
                Text(title).typography(.button)
            }
            .foregroundStyle(Palette.inkSecondary)
            .frame(maxWidth: .infinity, minHeight: Metrics.minTapTarget)
        }
        .buttonStyle(PressableButtonStyle())
    }
}
