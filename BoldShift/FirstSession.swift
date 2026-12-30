import SwiftUI

/// The first session without a date (DESIGN.md 24, boards 205–218): one idea, one line tried with Pip,
/// the same line said out loud, the first spark, and only then the climb it belongs to.
struct FirstSessionView: View {
    let model: AppModel
    let first: FirstStep
    let exerciseSeed: UInt64?
    /// What a friend asked them along for; it comes after this line.
    let friendStep: Challenge?
    let onBack: () -> Void

    private enum Page { case lesson, say, spark, ready }
    @State private var page: Page
    /// What they took from the lesson; nil when they skipped it.
    @State private var line: Int?
    @State private var variant = Variant.standard
    @State private var easier = false
    @State private var saving = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @AccessibilityFocusState private var titleFocused: Bool

    init(model: AppModel, first: FirstStep, exerciseSeed: UInt64?, friendStep: Challenge?, onBack: @escaping () -> Void) {
        self.model = model
        self.first = first
        self.exerciseSeed = exerciseSeed
        self.friendStep = friendStep
        self.onBack = onBack
        // The line they had picked, if it's still in the lesson: they go on from there.
        let choices = model.curriculum?.lesson(for: first.step)?.choices.indices
        let kept = model.place.setup?.choice.flatMap { choices?.contains($0) == true ? $0 : nil }
        _line = State(initialValue: kept)
        _page = State(initialValue: kept == nil ? .lesson : .say)
    }

    private var step: Challenge { first.step }
    private var path: Path { step.path }
    private var lesson: Lesson? { model.curriculum?.lesson(for: step) }

    var body: some View {
        ZStack {
            switch page {
            case .lesson:
                if let lesson {
                    LessonView(lesson: lesson, path: path, onBack: onBack, onClose: { move(to: .say) }) { choice in
                        line = choice
                        model.place.updateSetup { $0.choice = choice }
                        move(to: .say)
                    }
                    .transition(.opacity)
                }
            case .say: say.transition(.opacity)
            case .spark:
                FinishStepFlow(model: model, subject: .step(step), path: path, completedBefore: 0, variant: variant, sparksBefore: 0, isFirst: true,
                               setup: .init(did: first.did(variant), onBack: { move(to: .say) }) { felt in
                                   await model.finishFirstSession(situation: first.situation, exerciseSeed: exerciseSeed, line: line ?? 0,
                                                                  variant: variant, done: true, felt: felt, friendStep: friendStep)
                               }) { move(to: .ready) }
                    .transition(.opacity)
            case .ready:
                if let profile = model.savedProfile {
                    ClimbReadyView(progress: profile.progress(for: path), path: path, facts: facts(profile),
                                   action: String(localized: "Go to my climb"), onAction: model.enterClimb)
                        .transition(.opacity)
                }
            }
        }
        .foregroundStyle(Palette.ink)
        .background(Palette.ground.ignoresSafeArea())
    }

    private func move(to next: Page) {
        guard next != page else { return }
        withAnimation(Motion.change(reduceMotion)) { page = next }
    }

    private func facts(_ profile: Profile) -> [ClimbFact] {
        [ClimbFact(picture: .summit, text: String(localized: "\(path.title), in 60 small steps")),
         ClimbFact(picture: .flag, text: String(localized: "Step 1 is done")),
         model.curriculum?.resolved(profile: profile, path: path, day: 2)
             .map { ClimbFact(picture: .days, text: String(localized: "Tomorrow: \($0.title)")) },
         friendStep.map { ClimbFact(picture: .paths, text: String(localized: "With your friend: \($0.title)")) }
             ?? ClimbFact(picture: .camp, text: String(localized: "The first camp is seven steps, and free"))].compactMap(\.self)
    }

    // MARK: Right here, with Pip

    private var say: some View {
        GeometryReader { geometry in
            VStack(spacing: 0) {
                ScrollView {
                    VStack(alignment: .leading, spacing: Space.beside) {
                        TaskSceneView(scene: step.scene ?? .speak, step: 1)
                            .frame(height: dynamicTypeSize.isAccessibilitySize ? geometry.size.height * 0.3 : min(geometry.size.height * 0.42, geometry.size.width * 0.96))
                        VStack(alignment: .leading, spacing: Space.close) {
                            Eyebrow("Step 1 · Right here, with Pip")
                            Text(step.title).typography(.display).accessibilityAddTraits(.isHeader)
                                .accessibilityFocused($titleFocused)
                                .accessibilityIdentifier("here.title")
                            Text(step.text(for: variant) ?? step.description).typography(.body)
                                .accessibilityIdentifier("here.instruction")
                            if let lesson {
                                KeptCard(title: line == nil ? "Say" : "Your line", text: lesson.choices[line ?? 0].text)
                                    .accessibilityIdentifier("here.line")
                            }
                            TaskLink(title: "Make it easier", path: path) { easier = true }
                        }
                        .fixedSize(horizontal: false, vertical: true)
                        .padding(.horizontal, Inset.page)
                    }
                    .padding(.bottom, Space.peer)
                }
                .scrollBounceBehavior(.basedOnSize)
                .ignoresSafeArea(edges: .top)
                VStack(spacing: Space.close) {
                    PrimaryButton(title: variant == .alternative ? String(localized: "I did it") : String(localized: "I said it"), path: path) { move(to: .spark) }
                    QuietButton(title: "Later", action: later)
                }
                .disabled(saving)
                .padding(.horizontal, Inset.page)
                .padding(.bottom, Space.tight)
            }
        }
        .overlay(alignment: .topLeading) {
            BackButton { move(to: .lesson) }
                .padding(.horizontal, Inset.page)
        }
        .traySheet(isPresented: $easier) { ways }
        .onAppear { titleFocused = true }
    }

    /// Three sizes of the same step.
    private var ways: some View {
        VStack(alignment: .leading, spacing: Space.peer) {
            VStack(alignment: .leading, spacing: Space.tight) {
                Text("Say it your way").typography(.title).accessibilityAddTraits(.isHeader)
                Text("Each one counts in full.").typography(.body).foregroundStyle(Palette.inkSecondary)
            }
            VStack(spacing: Space.beside) {
                AnswerList(options: [(.standard, String(localized: "Out loud")), (.gentle, String(localized: "In a whisper")),
                                     (.alternative, String(localized: "In my head, or signed"))],
                           details: [.standard: String(localized: "The full step"), .gentle: String(localized: "Gentle"), .alternative: String(localized: "Private")],
                           selected: variant, path: path) {
                    variant = $0
                    easier = false
                }
            }
        }
    }

    /// The step, its line and its version wait on the climb.
    private func later() {
        guard !saving else { return }
        saving = true
        Task {
            if await model.finishFirstSession(situation: first.situation, exerciseSeed: exerciseSeed, line: line, variant: variant, done: false, friendStep: friendStep) {
                model.enterClimb()
            }
            saving = false
        }
    }
}

extension FirstStep {
    /// What they did, true to the version they chose.
    func did(_ variant: Variant) -> String {
        switch variant {
        case .standard: did
        case .gentle: String(localized: "You said your first line.")
        case .alternative: String(localized: "You practised your first line.")
        }
    }
}

extension PracticeSituation {
    /// The answers to "What would you like to get easier?".
    var goal: String {
        switch self {
        case .conversation: String(localized: "Starting a conversation")
        case .group: String(localized: "Speaking up in a group")
        case .presentation: String(localized: "Giving a talk")
        case .interview: String(localized: "Job interviews")
        case .boundary: String(localized: "Saying no")
        case .call: String(localized: "Phone calls")
        }
    }
    /// The plans page, in terms of what they came for (board 254).
    var plansHeading: String {
        switch self {
        case .conversation: String(localized: "Make starting a conversation easier")
        case .group: String(localized: "Make speaking up in a group easier")
        case .presentation: String(localized: "Make giving a talk easier")
        case .interview: String(localized: "Make job interviews easier")
        case .boundary: String(localized: "Make saying no easier")
        case .call: String(localized: "Make phone calls easier")
        }
    }
    /// The question about a date. Calls have none: they're rarely planned days ahead, and have no climb of their own.
    var dateQuestion: LocalizedStringKey? {
        switch self {
        case .conversation: "Is there an event coming up?"
        case .group: "Is there a meeting coming up?"
        case .presentation: "Is there a talk coming up?"
        case .interview: "Is there an interview coming up?"
        case .boundary: "Is there a hard conversation coming up?"
        case .call: nil
        }
    }
}
