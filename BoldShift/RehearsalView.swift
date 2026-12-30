import SwiftUI

/// Rehearse with Pip, as in mockups 11–15 and 24: one shell for every part (close, three-part
/// bar, Pip's prompt as a bubble, choices as cards, one pinned button), feedback in a gold sheet,
/// a done screen that hands off to today's step, and a tray before leaving. Driven by the
/// core `RehearsalSession`; no response is scored, recorded or saved.
struct RehearsalView: View {
    let situation: PracticeSituation
    let path: Path
    /// A specific script (for example a gentle revisit); otherwise the situation's own.
    var script: RehearsalScript?
    /// Today's step, for the hand-off on the done screen.
    var today: RehearsalStepTarget?
    var onGoToStep: (RehearsalStepTarget, String?) -> Void = { _, _ in }
    /// The quiet way out at the end: back to wherever the rehearsal was opened from.
    var backTitle: LocalizedStringKey = "Back to Practice"
    /// For a custom challenge's explicit return action. Held in memory by
    /// the caller, never saved: rehearsals record nothing.
    var onPractisedLine: ((String) -> Void)?
    /// Optional, device-only suggestion cooldown; never saves the rehearsal itself.
    var onRevisitPractised: (() -> Void)?
    @State private var openingLine: String?
    @State private var activeTarget: RehearsalStepTarget?
    @Environment(\.dismiss) private var dismiss
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @State private var session: RehearsalSession?
    @State private var leaving = false
    @State private var unavailable = false
    @State private var canSpeak = false
    /// Parts passed with "Skip this part", so the done screen only lists what was practised.
    @State private var skippedParts: Set<Int> = []

    var body: some View {
        Group {
            if let session {
                switch session.phase {
                case .completed: done(session)
                default: shell(session)
                }
            } else if unavailable {
                VStack(spacing: Space.beside) {
                    Text("Rehearsal unavailable").typography(.title)
                    Text("Try another situation in Practice.").typography(.body)
                        .foregroundStyle(Palette.inkSecondary)
                    Button("Go back") { dismiss() }
                        .buttonStyle(PrimaryFillStyle(path: path))
                }
                .padding(Inset.page)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                ProgressView().frame(maxWidth: .infinity, maxHeight: .infinity)
            }
        }
        .foregroundStyle(Palette.ink)
        .background(Palette.ground.ignoresSafeArea())
        .toolbar(.hidden, for: .navigationBar)
        .toolbar(.hidden, for: .tabBar)
        .task {
            guard session == nil else { return }
            if let script = script ?? (try? RehearsalLibrary.script(for: situation)) {
                activeTarget = today
                session = RehearsalSession(script: script)
            } else {
                unavailable = true
            }
        }
        .task { canSpeak = await Dictation.checkAvailable() }
        .traySheet(isPresented: $leaving) { leaveTray }
        .onChange(of: session?.phase) { _, phase in
            if phase == .ended { dismiss() }
        }
    }

    // MARK: Shell

    private func shell(_ session: RehearsalSession) -> some View {
        let step = session.currentStep
        let total = session.script.steps.count
        let guided = step?.format == .guidedPractice
        let inFeedback: Bool = {
            switch session.phase {
            case .feedback: true
            default: false
            }
        }()
        return VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: Space.beside) {
                CloseButton(label: "Leave rehearsal") { leaving = true }
                SegmentBar(done: session.completedParts, current: session.completedParts, path: path, total: total, label: "Rehearsal progress")
                Text("\(min(session.completedParts + 1, total))/\(total)")
                    // The bar already says "Part n of total" to VoiceOver.
                    .accessibilityHidden(true)
                    .typography(.caption).foregroundStyle(Palette.inkSecondary).monospacedDigit()
            }
            .padding(.horizontal, Inset.page)
            .padding(.top, Space.close)
            ScrollView {
                VStack(alignment: .leading, spacing: Space.peer) {
                    if inFeedback && dynamicTypeSize.isAccessibilitySize {
                        // Keep the header and leave button reachable; let feedback and
                        // its actions scroll instead of covering the whole screen.
                        feedbackSheet(session)
                    } else {
                        Text(guided ? String(localized: "Private practice · Part \(session.completedParts + 1)")
                                    : String(localized: "Rehearse · \(session.script.title)"))
                            .typography(.caption).textCase(.uppercase).tracking(0.5)
                            .foregroundStyle(Palette.inkSecondary)
                        if let step {
                            PipBubble(text: Self.spoken(step.prompt), mood: Self.mood(session.expression)).id(step.prompt)
                            content(step, session: session, locked: inFeedback)
                        }
                    }
                }
                .padding(.horizontal, Inset.page)
                .padding(.top, Space.peer)
                .padding(.bottom, Space.section)
            }
            .scrollBounceBehavior(.basedOnSize)
            .id(inFeedback && dynamicTypeSize.isAccessibilitySize)
            if !inFeedback { footer(session, guided: guided) }
        }
        .overlay(alignment: .bottom) {
            if inFeedback && !dynamicTypeSize.isAccessibilitySize {
                feedbackSheet(session)
                    .transition(reduceMotion ? .opacity : .move(edge: .bottom).combined(with: .opacity))
            }
        }
        .animation(Motion.change(reduceMotion), value: inFeedback)
        .haptic(.choose, trigger: session.selectedChoice?.id) { _, new in new != nil }
    }

    @ViewBuilder private func content(_ step: RehearsalStep, session: RehearsalSession, locked: Bool) -> some View {
        switch step.format {
        case .responseSelection(let choices), .dialogue(let choices):
            VStack(spacing: Space.beside) {
                ForEach(choices) { choice in
                    let selected = session.selectedChoice?.id == choice.id
                    // In feedback, only the chosen reply stays, as on mockup 24.
                    if !locked || selected {
                        ChoiceRow(title: choice.text, selected: selected, path: path) { act(expected: session.token) { try $0.select(choice.id, expected: session.token) } }
                            .disabled(locked)
                    }
                }
            }
        case .guidedPractice:
            Label { Text(onRevisitPractised == nil ? "Nothing is recorded or saved." : "Nothing you say is recorded. Trying it pauses this suggestion for a week.") } icon: { BrandIcon(kind: .lock, size: 14, showsAccent: false) }
                .typography(.caption).foregroundStyle(Palette.inkSecondary)
            if canSpeak, !locked { SpeakAloudCard().id(session.completedParts) }
        }
    }

    private func footer(_ session: RehearsalSession, guided: Bool) -> some View {
        VStack(spacing: Space.beside) {
            if !guided {
                Text("No scores. Every option is allowed.")
                    .typography(.caption).foregroundStyle(Palette.inkSecondary)
            }
            Button(guided ? "I tried it" : "See how it might land") { act(expected: session.token) { try $0.submit(expected: session.token) } }
                .buttonStyle(PrimaryFillStyle(path: path))
                .disabled(!session.canSubmit)
                .opacity(session.canSubmit ? 1 : 0.5)
            if guided && session.script.steps.count > 1 {
                Button("Skip this part") {
                    act(expected: session.token, skipping: true) { try $0.submit(expected: session.token) }
                }
                    .typography(.button).foregroundStyle(Palette.inkSecondary)
                    .frame(maxWidth: .infinity, minHeight: Metrics.minTapTarget)
            }
        }
        .padding(.horizontal, Inset.page)
        .padding(.bottom, Space.close)
    }

    /// Mockup 24: "How it might land" slides up in gold. No green or red, no right answer.
    private func feedbackSheet(_ session: RehearsalSession) -> some View {
        VStack(alignment: .leading, spacing: Space.beside) {
            HStack(spacing: Space.beside) {
                PipView(size: PipSize.mini, mood: .encouraging)
                Text("How it might land").typography(.title).foregroundStyle(Palette.onGold)
                    .accessibilityAddTraits(.isHeader)
            }
            if dynamicTypeSize.isAccessibilitySize, let choice = session.selectedChoice {
                Text(choice.text).typography(.label).foregroundStyle(Palette.onGold)
                    .fixedSize(horizontal: false, vertical: true)
            }
            if let line = session.perspective {
                TypewriterText(text: line)
                    .typography(.body).foregroundStyle(Palette.onGold)
                    .fixedSize(horizontal: false, vertical: true)
            }
            let actions = dynamicTypeSize.isAccessibilitySize
                ? AnyLayout(VStackLayout(spacing: Space.beside))
                : AnyLayout(HStackLayout(spacing: Space.beside))
            actions {
                Button("Try another") { act(expected: session.token) { try $0.exploreAnotherResponse(expected: session.token) } }
                    .buttonStyle(SecondaryFillStyle())
                Button("Continue") {
                    guard self.session?.token == session.token else { return }
                    if openingLine == nil { openingLine = session.selectedChoice?.text }
                    act(expected: session.token) { try $0.continueAfterFeedback(expected: session.token) }
                }
                    .buttonStyle(PrimaryFillStyle(path: path))
            }
            .padding(.top, Space.tight)
        }
        .padding(.horizontal, Inset.page)
        .padding(.top, Space.peer)
        .padding(.bottom, Space.beside)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(
            UnevenRoundedRectangle(topLeadingRadius: Metrics.trayRadius, topTrailingRadius: Metrics.trayRadius)
                .fill(Palette.goldTint)
                .elevation(.floating)
                .ignoresSafeArea(edges: .bottom)
        )
        .accessibilityElement(children: .contain)
    }

    // MARK: Done (mockups 14 and 40)

    private func done(_ session: RehearsalSession) -> some View {
        VStack(spacing: Space.beside) {
            HStack {
                Spacer()
                CloseButton { dismiss() }
            }
            ScrollView {
                VStack(spacing: Space.section) {
                    VStack(spacing: Space.close) {
                        PipView(size: PipSize.hero, mood: .celebrating)
                        Text("Rehearsal done.").typography(.display).accessibilityAddTraits(.isHeader)
                        Text(completionMessage(session))
                            .typography(.body).foregroundStyle(Palette.inkSecondary)
                    }
                    .multilineTextAlignment(.center)
                    practisedCard(session)
                    if let activeTarget { todayCard(activeTarget) }
                }
                .frame(maxWidth: .infinity)
            }
            .defaultScrollAnchor(.center, for: .alignment)
            .scrollBounceBehavior(.basedOnSize)
            .scrollClipDisabled() // the card's soft shadow reaches past its edges
            .scrollIndicators(.hidden)
            VStack(spacing: Space.beside) {
                if let activeTarget {
                    Button("Go to today's step") {
                        onGoToStep(activeTarget, openingLine)
                        dismiss()
                    }
                    .buttonStyle(PrimaryFillStyle(path: path))
                    Button(backTitle) { dismiss() }
                        .buttonStyle(SecondaryFillStyle())
                } else {
                    Button(backTitle) {
                        if let openingLine { onPractisedLine?(openingLine) }
                        dismiss()
                    }
                    .buttonStyle(PrimaryFillStyle(path: path))
                }
            }
        }
        .padding(.horizontal, Inset.page)
        .padding(.bottom, Space.close)
        .haptic(.finish, trigger: true)
    }

    private func completionMessage(_ session: RehearsalSession) -> String {
        let count = session.script.steps.count - skippedParts.count
        if count == 0 { return String(localized: "You explored this rehearsal. Come back any time.") }
        if count == 1 { return String(localized: "You finished one private practice part. That counts.") }
        return String(localized: "You finished \(count) private practice parts. That counts.")
    }

    private func todayCard(_ today: RehearsalStepTarget) -> some View {
        VStack(alignment: .leading, spacing: Space.beside) {
            Eyebrow("Your next step")
            HStack(spacing: Space.beside) {
                IconTile(kind: .climb, path: path)
                VStack(alignment: .leading, spacing: Space.tight) {
                    Text("Step \(today.number) · Today").typography(.caption).textCase(.uppercase)
                        .foregroundStyle(Palette.inkSecondary)
                    Text(today.title).typography(.label)
                        .accessibilityIdentifier("rehearsal.target.title")
                }
            }
        }
        .padding(Inset.card)
        .frame(maxWidth: .infinity, alignment: .leading)
        .cardSurface()
    }

    /// What you just did, one line per kind of part (mockup 40). Skipped parts are left out.
    @ViewBuilder private func practisedCard(_ session: RehearsalSession) -> some View {
        let kinds = practised(session)
        if !kinds.isEmpty {
            VStack(alignment: .leading, spacing: Space.beside) {
                Eyebrow("What you practised")
                VStack(alignment: .leading, spacing: Space.beside) {
                    ForEach(kinds, id: \.self) { kind in
                        HStack(spacing: Space.beside) {
                            Image(systemName: "checkmark").font(.footnote.weight(.heavy))
                                .foregroundStyle(Palette.accent(for: path))
                                .frame(width: Metrics.stepMark, height: Metrics.stepMark)
                                .background(Palette.tint(for: path), in: Circle())
                                .accessibilityHidden(true)
                            Text(kind).typography(.label)
                        }
                        .accessibilityElement(children: .combine)
                    }
                }
            }
            .padding(Inset.card)
            .frame(maxWidth: .infinity, alignment: .leading)
            .cardSurface()
        }
    }

    private func practised(_ session: RehearsalSession) -> [String] {
        var kinds: [String] = []
        for (index, step) in session.script.steps.enumerated() where !skippedParts.contains(index) {
            let kind = switch step.format {
            case .responseSelection: String(localized: "Chose a reply")
            case .dialogue: String(localized: "Responded to a follow-up")
            case .guidedPractice: String(localized: "Practised it your way")
            }
            if !kinds.contains(kind) { kinds.append(kind) }
        }
        return kinds
    }

    // MARK: Leave (mockup 15)

    private var leaveTray: some View {
        VStack(alignment: .leading, spacing: Space.beside) {
            PipView(size: PipSize.small, mood: .resting, idle: false)
            Text("Leave this rehearsal?").typography(.title)
            Text("Nothing is saved. You can start again any time.")
                .typography(.body).foregroundStyle(Palette.inkSecondary)
                .fixedSize(horizontal: false, vertical: true)
            Button("Keep practising") { leaving = false }
                .buttonStyle(PrimaryFillStyle(path: path))
            Button("Leave") {
                leaving = false
                if let token = session?.token {
                    act(expected: token) { try $0.end(expected: token) }
                }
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
    private func act(expected: RehearsalSession.Token, skipping: Bool = false, _ change: (inout RehearsalSession) throws -> Void) {
        guard var current = session, current.token == expected else { return }
        do {
            let wasCompleted = current.phase == .completed
            let previousPart = current.completedParts
            try change(&current)
            if skipping { skippedParts.insert(previousPart) }
            withAnimation(Motion.change(reduceMotion)) { session = current }
            if !wasCompleted, current.phase == .completed, skippedParts.count < current.script.steps.count {
                onRevisitPractised?()
            }
        } catch {
            // Stale or unavailable: the screen already reflects the latest state.
        }
    }
}
