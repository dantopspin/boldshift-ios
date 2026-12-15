import SwiftUI

/// Rehearse with Pip, as in mockups 11–15 and 24: one shell for every part (close, three-part
/// bar, Pip's prompt as a bubble, choices as cards, one pinned button), feedback in a gold sheet,
/// a done screen that hands off to today's step, and a tray before leaving. Driven by the
/// core `RehearsalSession`; nothing is scored, recorded or saved.
struct RehearsalView: View {
    let situation: PracticeSituation
    let path: Path
    /// A specific script (for example a gentle revisit); otherwise the situation's own.
    var script: RehearsalScript?
    /// Today's step, for the hand-off on the done screen.
    var today: (number: Int, title: String)?
    var onGoToStep: () -> Void = {}
    /// The quiet way out at the end: back to wherever the rehearsal was opened from.
    var backTitle: LocalizedStringKey = "Back to Practice"
    /// Given the opening line you chose, when you go on to today's step. Held in memory by the
    /// caller, never saved: rehearsals record nothing.
    var onPractisedLine: ((String) -> Void)?
    @State private var openingLine: String?
    @Environment(\.dismiss) private var dismiss
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.scenePhase) private var scenePhase
    @State private var lifecycle: RehearsalLifecycle?
    @State private var completionPulse = 0
    @State private var loadFailed = false
    private var session: RehearsalSession? { lifecycle?.session }
    @State private var leaving = false

    var body: some View {
        Group {
            if let session {
                switch session.phase {
                case .completed: done(session)
                default: shell(session)
                }
            } else if loadFailed {
                VStack(spacing: Metrics.medium) {
                    Text("This rehearsal couldn't be opened.").typography(.body)
                    Button("Back") { dismiss() }.buttonStyle(PrimaryFillStyle(path: path))
                }.padding(Metrics.pageInset)
            } else {
                ProgressView().frame(maxWidth: .infinity, maxHeight: .infinity)
            }
        }
        .foregroundStyle(Palette.ink)
        .background(Palette.ground.ignoresSafeArea())
        .toolbar(.hidden, for: .navigationBar)
        .toolbar(.hidden, for: .tabBar)
        .task {
            guard lifecycle == nil else { return }
            if let script = script ?? (try? RehearsalLibrary.script(for: situation)) {
                lifecycle = RehearsalLifecycle(script: script)
                if scenePhase != .active { lifecycle?.suspend() }
            } else { loadFailed = true }
        }
        .traySheet(isPresented: $leaving) { leaveTray }
        .onChange(of: scenePhase) { _, phase in
            switch phase {
            case .inactive: lifecycle?.suspend()
            case .active: lifecycle?.resume()
            case .background:
                lifecycle?.discard()
                openingLine = nil
                leaving = false
                dismiss()
            @unknown default: lifecycle?.suspend()
            }
        }
        .haptic(.success, trigger: completionPulse) { _, new in new > 0 }
    }

    // MARK: Shell

    private func shell(_ session: RehearsalSession) -> some View {
        let step = session.currentStep
        let total = session.script.steps.count
        let guided = step?.format == .guidedPractice
        let inFeedback: Bool = {
            switch session.phase {
            case .feedback, .compositionFeedback: true
            default: false
            }
        }()
        return VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: Metrics.medium) {
                Button { leaving = true } label: {
                    Image(systemName: "xmark").font(.footnote.weight(.heavy)).foregroundStyle(Palette.inkSecondary)
                        .frame(width: Metrics.minTapTarget, height: Metrics.minTapTarget)
                        .background(Palette.card, in: Circle())
                        .shadow(color: Palette.ink.opacity(0.06), radius: 4, y: 2)
                }
                .accessibilityLabel("Leave rehearsal")
                SegmentBar(done: session.completedParts, current: session.completedParts, path: path, total: total, label: "Rehearsal progress")
                Text("\(min(session.completedParts + 1, total))/\(total)")
                    // The bar already says "Part n of total" to VoiceOver.
                    .accessibilityHidden(true)
                    .typography(.caption).foregroundStyle(Palette.inkSecondary).monospacedDigit()
            }
            .padding(.horizontal, Metrics.pageInset)
            .padding(.top, Metrics.small)
            ScrollViewReader { proxy in
            ScrollView {
                VStack(alignment: .leading, spacing: Metrics.medium + 4) {
                    Text(guided ? String(localized: "Private practice · Part \(session.completedParts + 1)")
                                : String(localized: "Rehearse · \(situation.title)"))
                        .typography(.caption).textCase(.uppercase).tracking(0.5)
                        .foregroundStyle(Palette.inkSecondary)
                    if let step {
                        PipBubble(text: Self.spoken(step.prompt), mood: Self.mood(session.expression)).id("prompt")
                        content(step, session: session, locked: inFeedback)
                        if inFeedback { feedbackSheet(session).id("feedback") }
                    }
                }
                .padding(.horizontal, Metrics.pageInset)
                .padding(.top, Metrics.medium + 4)
                .padding(.bottom, Metrics.large)
            }
            .scrollBounceBehavior(.basedOnSize)
            .onChange(of: inFeedback) { _, shown in
                withAnimation(reduceMotion ? nil : Motion.smooth) {
                    proxy.scrollTo(shown ? "feedback" : "prompt", anchor: .top)
                }
            }
            .onChange(of: session.completedParts) { _, _ in proxy.scrollTo("prompt", anchor: .top) }
            }
            if !inFeedback { footer(session, guided: guided) }
        }
        .animation(reduceMotion ? Motion.crossFade : Motion.smooth, value: inFeedback)
        .haptic(.selection, trigger: session.selectedChoice?.id)
    }

    @ViewBuilder private func content(_ step: RehearsalStep, session: RehearsalSession, locked: Bool) -> some View {
        switch step.format {
        case .responseSelection(let choices), .dialogue(let choices):
            VStack(spacing: 10) {
                ForEach(choices) { choice in
                    let selected = session.selectedChoice?.id == choice.id
                    // In feedback, only the chosen reply stays, as on mockup 24.
                    if !locked || selected {
                        ChoiceRow(title: choice.text, selected: selected, path: path) { act(.select(choice.id), expected: session.token) }
                            .disabled(locked)
                    }
                }
            }
        case .composition(let parts):
            VStack(alignment: .leading, spacing: Metrics.medium + 4) {
                ForEach(Array(parts.enumerated()), id: \.element.id) { index, part in
                    VStack(alignment: .leading, spacing: Metrics.small) {
                        Eyebrow(LocalizedStringKey(part.label))
                        ForEach(part.options) { option in
                            let selected = session.compositionSelections[safe: index]??.id == option.id
                            ChoiceRow(title: option.text, selected: selected, path: path) {
                                act(.selectPart(part.id, option.id), expected: session.token)
                            }
                            .disabled(locked)
                        }
                    }
                }
            }
        case .guidedPractice:
            Label { Text("Nothing is recorded or saved.") } icon: { BrandIcon(kind: .lock, size: 14, showsAccent: false) }
                .typography(.caption).foregroundStyle(Palette.inkSecondary)
        }
    }

    private func footer(_ session: RehearsalSession, guided: Bool) -> some View {
        VStack(spacing: Metrics.tight) {
            if !guided {
                Text("No scores. More than one response can be reasonable.")
                    .typography(.caption).foregroundStyle(Palette.inkSecondary)
            }
            Button(guided ? "I tried it" : session.script.id.hasPrefix("perspective.") ? "Explore this perspective" : "See how it might land") { act(.submit, expected: session.token) }
                .buttonStyle(PrimaryFillStyle(path: path))
                .disabled(!session.canSubmit)
                .opacity(session.canSubmit ? 1 : 0.5)
            if guided && session.script.steps.count > 1 {
                Button("Skip this part") { act(.submit, expected: session.token) }
                    .typography(.button).foregroundStyle(Palette.inkSecondary)
                    .frame(maxWidth: .infinity, minHeight: Metrics.minTapTarget)
            }
        }
        .padding(.horizontal, Metrics.pageInset)
        .padding(.bottom, Metrics.small)
    }

    /// Mockup 24: "How it might land" slides up in gold. No green or red, no right answer.
    private func feedbackSheet(_ session: RehearsalSession) -> some View {
        let lines = session.perspective.map { [$0] } ?? session.compositionPerspectives
        return VStack(alignment: .leading, spacing: Metrics.medium) {
            HStack(spacing: Metrics.medium) {
                PipView(size: 46, mood: .encouraging, glow: false)
                Text(session.script.id.hasPrefix("perspective.") ? "Another perspective" : "How it might land").typography(.title).foregroundStyle(Palette.onGold)
            }
            ForEach(lines, id: \.self) { line in
                TypewriterText(text: line)
                    .typography(.body).foregroundStyle(Palette.onGold)
                    .fixedSize(horizontal: false, vertical: true)
            }
            ViewThatFits(in: .horizontal) {
                feedbackActions(session, vertical: false)
                feedbackActions(session, vertical: true)
            }
        }
        .padding(.horizontal, Metrics.pageInset)
        .padding(.vertical, Metrics.medium)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Palette.goldTint, in: RoundedRectangle(cornerRadius: Metrics.cardRadius))
        .accessibilityElement(children: .contain)
    }

    private func feedbackActions(_ session: RehearsalSession, vertical: Bool) -> some View {
        let layout = vertical ? AnyLayout(VStackLayout(spacing: Metrics.small)) : AnyLayout(HStackLayout(spacing: Metrics.small))
        return layout {
                Button("Try another") { act(.retry, expected: session.token) }
                    .buttonStyle(SecondaryFillStyle(fill: Palette.card))
                Button("Continue") {
                    let line = session.selectedChoice?.text ?? session.composedResponse
                    if act(.next, expected: session.token), session.completedParts == 0,
                       !session.script.id.hasPrefix("perspective.") {
                        openingLine = line
                    }
                }
                    .buttonStyle(PrimaryFillStyle(path: path))
            }
    }

    // MARK: Done (mockup 14)

    private func done(_ session: RehearsalSession) -> some View {
        ScrollView {
        VStack(spacing: Metrics.medium) {
            HStack {
                Spacer()
                Button { dismiss() } label: {
                    Image(systemName: "xmark").font(.footnote.weight(.heavy)).foregroundStyle(Palette.inkSecondary)
                        .frame(width: Metrics.minTapTarget, height: Metrics.minTapTarget)
                        .background(Palette.card, in: Circle())
                }
                .accessibilityLabel("Close")
            }
            PipView(size: 140, mood: .celebrating, idle: false)
                .padding(.top, Metrics.large)
            Text("Rehearsal done.").typography(.display).accessibilityAddTraits(.isHeader)
            Text("You finished a private rehearsal. That counts as practice, not a completed mountain step.")
                .typography(.body).foregroundStyle(Palette.inkSecondary)
                .multilineTextAlignment(.center)
            if let today {
                VStack(alignment: .leading, spacing: Metrics.small) {
                    Eyebrow("Ready for the real thing?")
                    HStack(spacing: Metrics.medium) {
                        IconTile(kind: .climb, path: path)
                        VStack(alignment: .leading, spacing: 0) {
                            Text("Step \(today.number) · Today").typography(.caption).textCase(.uppercase)
                                .foregroundStyle(Palette.inkSecondary)
                            Text(today.title).typography(.label)
                        }
                    }
                }
                .padding(Metrics.cardPadding)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(Palette.card, in: RoundedRectangle(cornerRadius: Metrics.cardRadius))
                .padding(.top, Metrics.small)
            }
            Spacer()
            if today != nil {
                Button("Go to today's step") {
                    if let openingLine { onPractisedLine?(openingLine) }
                    onGoToStep(); dismiss()
                }
                    .buttonStyle(PrimaryFillStyle(path: path))
            }
            Button(backTitle) { dismiss() }
                .typography(.button).foregroundStyle(Palette.inkSecondary)
                .frame(maxWidth: .infinity, minHeight: Metrics.minTapTarget)
        }
        .padding(.horizontal, Metrics.pageInset)
        .padding(.bottom, Metrics.small)
        }
        .scrollBounceBehavior(.basedOnSize)
    }

    // MARK: Leave (mockup 15)

    private var leaveTray: some View {
        VStack(alignment: .leading, spacing: Metrics.medium) {
            PipView(size: 52, mood: .resting, glow: false, idle: false)
            Text("Leave this rehearsal?").typography(.title)
            Text("Nothing is saved. You can start again any time from Practice.")
                .typography(.body).foregroundStyle(Palette.inkSecondary)
                .fixedSize(horizontal: false, vertical: true)
            Button("Keep practising") { leaving = false }
                .buttonStyle(PrimaryFillStyle(path: path))
            Button("Leave") {
                leaving = false
                lifecycle?.discard()
                openingLine = nil
                dismiss()
            }
            .typography(.button).foregroundStyle(Palette.inkSecondary)
            .frame(maxWidth: .infinity, minHeight: Metrics.minTapTarget)
        }
    }

    /// The engine's expression, drawn as Pip's face (mockup 33).
    static func mood(_ expression: PipExpression) -> PipView.Mood {
        switch expression {
        case .welcoming: .welcoming
        case .curious: .curious
        case .listening: .listening
        case .encouraging: .encouraging
        case .celebrating: .celebrating
        case .resting: .resting
        }
    }

    /// Pip says the line in its own bubble, so a leading "Pip · …:" speaker label is dropped.
    static func spoken(_ prompt: String) -> String {
        guard prompt.hasPrefix("Pip"), let colon = prompt.firstIndex(of: ":") else { return prompt }
        return prompt[prompt.index(after: colon)...].trimmingCharacters(in: .whitespaces)
    }

    /// Every action carries the session's token, so a late or repeated tap can't apply twice.
    @discardableResult
    private func act(_ action: RehearsalLifecycle.Action, expected: RehearsalSession.Token) -> Bool {
        guard var owner = lifecycle, let previous = owner.session else { return false }
        do {
            try owner.send(action, expected: expected)
            withAnimation(reduceMotion ? Motion.crossFade : Motion.smooth) { lifecycle = owner }
            if previous.phase != .completed && owner.session?.phase == .completed { completionPulse += 1 }
            return true
        } catch {
            return false
        }
    }
}
