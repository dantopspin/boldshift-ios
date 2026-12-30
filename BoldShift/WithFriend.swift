import SwiftUI
import UIKit

/// Apple's share sheet, for when the app needs to know whether something was sent.
struct ShareSheet: UIViewControllerRepresentable {
    let items: [Any]
    let onDone: (_ sent: Bool) -> Void
    func makeUIViewController(context: Context) -> UIActivityViewController {
        let controller = UIActivityViewController(activityItems: items, applicationActivities: nil)
        controller.completionWithItemsHandler = { _, sent, _, _ in onDone(sent) }
        return controller
    }
    func updateUIViewController(_ controller: UIActivityViewController, context: Context) {}
}

/// Tomorrow's step by its picture and name, on Climb and on the page that asks a friend along.
struct TomorrowStep: View {
    let step: Challenge
    let second: Bool
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    var body: some View {
        HStack(spacing: Space.beside) {
            if !dynamicTypeSize.isAccessibilitySize {
                TaskSceneView(scene: step.scene ?? .speak, second: second, step: step.day, showsPip: false)
                    .frame(width: 104, height: 88)
                    .clipShape(RoundedRectangle(cornerRadius: Metrics.chipCardRadius))
            }
            VStack(alignment: .leading, spacing: Space.tight) {
                Text("Tomorrow").typography(.caption).textCase(.uppercase).tracking(0.5).foregroundStyle(Palette.goldText)
                Text(step.title).typography(.title)
            }
            .fixedSize(horizontal: false, vertical: true)
        }
        .accessibilityElement(children: .combine)
    }
}

/// Board 246: the app writes the message, they can change it, and nothing else is sent.
struct AskFriendView: View {
    let step: Challenge
    let second: Bool
    let path: Path
    let onAsked: () -> Void
    @State private var words: String
    @State private var sharing = false
    @FocusState private var writing: Bool
    @Environment(\.dismiss) private var dismiss
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    private static let maximumLength = 300
    private var clean: String { words.trimmingCharacters(in: .whitespacesAndNewlines) }

    init(step: Challenge, second: Bool, path: Path, onAsked: @escaping () -> Void) {
        self.step = step
        self.second = second
        self.path = path
        self.onAsked = onAsked
        _words = State(initialValue: String(localized: "Tomorrow I'm doing this: “\(step.title)”. Do it too, and tell me how it went?"))
    }

    var body: some View {
        VStack(spacing: 0) {
            CloseButton { dismiss() }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.horizontal, Inset.page)
                .padding(.top, Space.close)
            ScrollView {
                VStack(spacing: Space.section) {
                    VStack(spacing: Space.close) {
                        Text("Who'd do this one with you?").typography(.display).accessibilityAddTraits(.isHeader)
                        Text("They get tomorrow's step and this message.").typography(.body).foregroundStyle(Palette.inkSecondary)
                    }
                    .multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
                    card
                    Text("Nothing else is sent.").typography(.label).foregroundStyle(Palette.inkSecondary)
                    if dynamicTypeSize.isAccessibilitySize { buttons }
                }
                .padding(.horizontal, Inset.page)
                .padding(.vertical, Space.beside)
            }
            .scrollBounceBehavior(.basedOnSize)
            .scrollDismissesKeyboard(.interactively)
            if !dynamicTypeSize.isAccessibilitySize, !writing {
                buttons.padding(.horizontal, Inset.page).padding(.bottom, Space.tight)
            }
        }
        .foregroundStyle(Palette.ink)
        .background(Palette.ground.ignoresSafeArea())
        .sheet(isPresented: $sharing) {
            ShareSheet(items: ([clean, StepInvite(stepID: step.id).url(on: ShareLinks.site)] as [Any?]).compactMap(\.self)) { sent in
                sharing = false
                guard sent else { return }
                onAsked()
                dismiss()
            }
            .presentationDetents([.medium, .large])
        }
    }

    private var card: some View {
        VStack(alignment: .leading, spacing: Space.beside) {
            TomorrowStep(step: step, second: second)
            Divider()
            TextField("Your message", text: $words, axis: .vertical)
                .typography(.body)
                .focused($writing)
                .submitLabel(.done)
                .onChange(of: words) { _, new in
                    if new.hasSuffix("\n") { words = String(new.dropLast()); writing = false }
                    else if new.count > Self.maximumLength { words = String(new.prefix(Self.maximumLength)) }
                }
                .accessibilityLabel("Your message")
                .accessibilityIdentifier("friend.words")
            if !writing { TaskLink(title: "Change the words", path: path) { writing = true } }
        }
        .padding(Inset.card)
        .frame(maxWidth: .infinity, alignment: .leading)
        .cardSurface()
    }

    private var buttons: some View {
        VStack(spacing: Space.close) {
            PrimaryButton(title: String(localized: "Choose a friend"), path: path) { writing = false; sharing = true }
                .disabled(clean.isEmpty)
            QuietButton(title: "On my own this time") { dismiss() }
        }
    }
}

/// Board 248: the first thing a friend sees is the step itself, not the app.
struct FriendStepView: View {
    let step: Challenge
    let second: Bool
    let path: Path
    /// What happens after "I'm in", or why it has to wait.
    let note: LocalizedStringKey
    let action: String
    let onAction: () -> Void
    let quiet: LocalizedStringKey
    let onQuiet: () -> Void
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @AccessibilityFocusState private var titleFocused: Bool

    var body: some View {
        GeometryReader { geometry in
            VStack(spacing: 0) {
                ScrollView {
                    VStack(alignment: .leading, spacing: Space.beside) {
                        TaskSceneView(scene: step.scene ?? .speak, second: second, step: step.day)
                            .frame(height: dynamicTypeSize.isAccessibilitySize ? geometry.size.height * 0.3 : min(geometry.size.height * 0.46, geometry.size.width * 0.96))
                        VStack(alignment: .leading, spacing: Space.beside) {
                            Eyebrow("A friend asked you along")
                            Text(step.title).typography(.display).accessibilityAddTraits(.isHeader)
                                .accessibilityFocused($titleFocused)
                                .accessibilityIdentifier("friend.title")
                            Text(step.description).typography(.body)
                            TrueLine(text: note)
                        }
                        .fixedSize(horizontal: false, vertical: true)
                        .padding(.horizontal, Inset.page)
                        if dynamicTypeSize.isAccessibilitySize { buttons.padding(.top, Space.beside) }
                    }
                    .padding(.bottom, Space.peer)
                }
                .scrollBounceBehavior(.basedOnSize)
                .ignoresSafeArea(edges: .top)
                if !dynamicTypeSize.isAccessibilitySize { buttons.padding(.bottom, Space.tight) }
            }
        }
        .foregroundStyle(Palette.ink)
        .background(Palette.ground.ignoresSafeArea())
        .onAppear { titleFocused = true }
    }

    private var buttons: some View {
        VStack(spacing: Space.close) {
            PrimaryButton(title: action, path: path, action: onAction)
            QuietButton(title: quiet, action: onQuiet)
        }
        .padding(.horizontal, Inset.page)
    }
}
