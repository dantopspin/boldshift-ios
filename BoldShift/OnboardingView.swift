import SwiftUI

/// What's coming up decides the way in. A planned event gets its own climb (`EventSetupView`).
/// Otherwise: optional setup questions, a private one-response rehearsal before the
/// time preference, and the climb reveal. The rehearsal never awards progress.
private enum SetupStep: Int, Comparable {
    case welcome, comingUp, event, path, situation, practice, time, making, reveal
    static func < (a: Self, b: Self) -> Bool { a.rawValue < b.rawValue }
    /// Segments filled and the one in progress, for the three-part bar.
    var progress: (done: Int, current: Int) {
        switch self {
        case .welcome, .comingUp, .event, .path: (0, 0)
        case .situation: (1, 1)
        case .practice: (2, 2)
        case .time: (2, 2)
        case .making, .reveal: (3, 3)
        }
    }
}

struct OnboardingView: View {
    let model: AppModel
    @State private var step: SetupStep = .welcome
    @State private var exerciseSeed: UInt64? = {
        #if DEBUG
        if DebugSeed.requested != nil { return nil }
        #endif
        return UInt64.random(in: 1...UInt64.max)
    }()
    @State private var importingBackup = false
    @State private var inspectingBackup = false
    @State private var inspectionTask: Task<Void, Never>?
    private struct BackupCandidate {
        let data: Data
        let completed: Int
    }
    @State private var setupBackup: BackupCandidate?
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @AccessibilityFocusState private var questionFocused: Bool
    @State private var path: Path = .social
    /// Set when the first question already gave the path and the situation.
    @State private var comingUp: ComingUp?
    @State private var situation: PracticeSituation?
    @State private var preference: StartingPreference = .standard
    @State private var firstVariant: Variant = .standard
    @State private var firstGuess: Nerves?
    @State private var useOtherFirstExercise = false
    @State private var saving = false
    /// The climb is shown being made once, not again after going back.
    @State private var made = false
    @State private var showingSupport = false
    @State private var introSession: RehearsalSession?

    var body: some View {
        ZStack {
            switch step {
            // A screen fading out takes no taps, so a quick second tap can't land on it.
            case .welcome: welcome.transition(.opacity).allowsHitTesting(step == .welcome)
            case .comingUp: comingUpQuestion.transition(.opacity).allowsHitTesting(step == .comingUp)
            case .event:
                if let comingUp {
                    EventSetupView(model: model, situation: comingUp.situation, path: comingUp.path, exerciseSeed: exerciseSeed) { move(to: .comingUp) }
                        .id(comingUp)
                        .transition(.opacity).allowsHitTesting(step == .event)
                }
            case .making:
                MakingClimbView(path: path, lines: MakingLine.lines(path: path, situation: situation, preference: preference, firstStep: firstStep)) {
                    guard step == .making else { return }
                    made = true
                    move(to: .reveal)
                }
                .transition(.opacity).allowsHitTesting(step == .making)
            case .reveal: reveal.transition(.opacity).allowsHitTesting(step == .reveal)
            case .practice: practiceScreen.transition(.opacity).allowsHitTesting(step == .practice)
            default: questionScreen.transition(.opacity).allowsHitTesting(step == .path || step == .situation || step == .time)
            }
        }
        .foregroundStyle(Palette.ink)
        .background(Palette.ground.ignoresSafeArea())
        .tint(Palette.accent(for: path))
        .disabled(model.busy || inspectingBackup || saving)
        .onChange(of: step) { _, _ in questionFocused = true }
        .onChange(of: path) { _, newPath in
            useOtherFirstExercise = false
            firstGuess = nil
            situation = RehearsalLibrary.compatibleSituation(situation, for: newPath)
        }
        .supportTray(isPresented: $showingSupport)
        .fileImporter(isPresented: $importingBackup, allowedContentTypes: [.json]) { result in
            guard case .success(let url) = result, let curriculum = model.curriculum else { return }
            inspectingBackup = true
            inspectionTask = Task {
                do {
                    let inspected = try await ProgressStore.inspectBackup(at: url, curriculum: curriculum)
                    guard !Task.isCancelled else { return }
                    setupBackup = BackupCandidate(data: inspected.data, completed: inspected.completed)
                } catch {
                    guard !Task.isCancelled else { return }
                    model.message = String(localized: "This file is not a valid supported BoldShift backup.")
                }
                inspectingBackup = false
                inspectionTask = nil
            }
        }
        .onDisappear {
            inspectionTask?.cancel()
            inspectionTask = nil
            inspectingBackup = false
        }
        .alert("Restore your backup?", isPresented: Binding(get: { setupBackup != nil }, set: { if !$0 { setupBackup = nil } }), presenting: setupBackup) { candidate in
            Button("Restore progress") {
                setupBackup = nil
                Task { _ = await model.importOnboardingBackup(candidate.data) }
            }
            Button("Cancel", role: .cancel) { setupBackup = nil }
        } message: { candidate in
            Text("This backup contains \(completedSteps(candidate.completed)). Restore it instead of starting a new climb.")
        }
    }

    // MARK: Welcome (mockup 8)

    private var welcome: some View {
        ZStack(alignment: .top) {
            // The Climb scene, full screen, as mockup 8 draws it.
            TrailScene(progress: PathProgress(path: .social), path: .social, showsPip: false)
                .ignoresSafeArea()
            LinearGradient(stops: [.init(color: Palette.ground.opacity(0), location: 0.30),
                                   .init(color: Palette.ground.opacity(0.96), location: 0.62)],
                           startPoint: .top, endPoint: .bottom)
                .ignoresSafeArea()
            // At large accessibility sizes the welcome content scrolls instead of
            // colliding with the mascot or placing the first action off-screen.
            GeometryReader { geometry in
                ScrollView {
                    VStack(alignment: .leading, spacing: Space.beside) {
                        PipView(size: PipSize.large, idle: !showingSupport && !importingBackup && setupBackup == nil && !inspectingBackup && model.message == nil)
                            .accessibilityElement(children: .ignore)
                            .accessibilityHidden(false)
                            .accessibilityLabel("Pip, a small flame")
                            .accessibilityAddTraits(.isImage)
                            .frame(maxWidth: .infinity)
                            .padding(.top, Space.peer)
                        Spacer(minLength: Space.peer)
                        Text("BoldShift").typography(.cardTitle)
                        Text("Confidence is a skill.\nTrain it.")
                            .typography(.display)
                            .accessibilityAddTraits(.isHeader)
                            .accessibilityFocused($questionFocused)
                        Text("Practise what to say with Pip, then build confidence through small real-world steps.")
                            .typography(.body)
                            .foregroundStyle(Palette.inkSecondary)
                        VStack(alignment: .leading, spacing: Space.beside) {
                            promise(.climb, "60 steps, eight camps, one summit")
                            promise(.tent, "No deadlines, no streak punishment")
                            promise(.lock, "Private, saved on this iPhone")
                        }
                        .padding(.top, Space.tight)
                        PrimaryButton(title: String(localized: "Get started"), path: path) { move(to: .comingUp) }
                            .padding(.top, Space.close)
                        Button("Restore a backup") { importingBackup = true }
                            .typography(.button)
                            .foregroundStyle(Palette.accent(for: path))
                            .frame(maxWidth: .infinity, minHeight: Metrics.minTapTarget)
                        footnote
                    }
                    .padding(.horizontal, Inset.page)
                    .padding(.bottom, Space.close)
                    .frame(minHeight: geometry.size.height, alignment: .bottom)
                }
                .scrollBounceBehavior(.basedOnSize)
                .clippedBelowStatusBar()
            }
        }
    }

    private func promise(_ kind: BrandIcon.Kind, _ text: LocalizedStringKey) -> some View {
        HStack(spacing: Space.beside) {
            IconTile(kind: kind, path: path)
            Text(text).typography(.button)
        }
        // One element per promise: VoiceOver reads the sentence, the icon is decoration.
        .accessibilityElement(children: .combine)
    }

    private var footnote: some View {
        ViewThatFits(in: .horizontal) {
            HStack(spacing: Space.tight) {
                Text("Skills practice, not therapy.").foregroundStyle(Palette.inkSecondary)
                supportLink
            }
            VStack(spacing: Space.tight) {
                Text("Skills practice, not therapy.").foregroundStyle(Palette.inkSecondary)
                supportLink
            }
        }
        .typography(.caption)
        .frame(maxWidth: .infinity, minHeight: Metrics.minTapTarget)
        .multilineTextAlignment(.center)
    }

    private var supportLink: some View {
        Button("Need more support?") { showingSupport = true }
            .fontWeight(.heavy)
            .underline()
            .foregroundStyle(Palette.accent(for: path))
            .frame(minHeight: Metrics.minTapTarget)
            .contentShape(Rectangle())
    }

    // MARK: What's coming up (board 79)

    private var comingUpQuestion: some View {
        AskPage(done: 0, total: 3, path: path, onBack: { move(to: .welcome) }, mood: .hiding, pipSize: PipSize.medium) {
            AnyView(Text("What's coming up?").typography(.display).accessibilityAddTraits(.isHeader))
        } answers: {
            AnswerList(options: ComingUp.allCases.map { ($0, $0.title) }, selected: comingUp, path: path) { answer in
                comingUp = answer
                path = answer.path
                situation = answer.situation
                if model.curriculum?.hasClimb(for: answer.situation) == true { move(to: .event) } else { enterPractice() }
            }
            QuietButton(title: "Nothing yet") {
                comingUp = nil
                situation = nil
                move(to: .path)
            }
        }
    }

    // MARK: Questions (mockups 9, 20, 21)

    private var questionScreen: some View {
        VStack(alignment: .leading, spacing: 0) {
            topBar
                .padding(.horizontal, Inset.page)
            ScrollView {
                    VStack(alignment: .leading, spacing: Space.peer) {
                        switch step {
                        case .path: pathQuestion
                        case .situation: situationQuestion
                        default: timeQuestion
                        }
                    }
                    .padding(.horizontal, Inset.page)
                    .padding(.top, Space.close)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .id(step)
                }
                .scrollBounceBehavior(.basedOnSize)
            VStack(spacing: Space.beside) {
                let renderedStep = step
                PrimaryButton(title: String(localized: "Continue"), path: path) {
                    guard step == renderedStep else { return }
                    advance()
                }
                if step == .path { footnote }
            }
            .padding(.horizontal, Inset.page)
            .padding(.top, Space.close)
            .padding(.bottom, Space.close)
        }
    }

    private var topBar: some View {
        let renderedStep = step
        return HStack(spacing: Space.beside) {
            Button {
                guard step == renderedStep else { return }
                back()
            } label: {
                Image(systemName: "chevron.left")
                    .font(.body.weight(.bold))
                    .frame(width: Metrics.minTapTarget, height: Metrics.minTapTarget)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .padding(.leading, -Space.beside)
            .accessibilityLabel("Back")
            SegmentBar(done: step.progress.done, current: step.progress.current, path: path)
            Button("Skip") {
                guard step == renderedStep else { return }
                skip()
            }
                .typography(.button)
                .foregroundStyle(Palette.inkSecondary)
                .frame(minHeight: Metrics.minTapTarget)
        }
        .frame(height: Metrics.minTapTarget + 8)
    }

    private var pathQuestion: some View {
        VStack(alignment: .leading, spacing: Space.beside) {
            Eyebrow("Question 1 of 3")
            Text("What would you like to get better at?")
                .typography(.display)
                .accessibilityAddTraits(.isHeader)
                .accessibilityFocused($questionFocused)
            Text("Pick one path to start. You can switch any time.")
                .typography(.body)
                .foregroundStyle(Palette.inkSecondary)
                .padding(.bottom, Space.tight)
            ForEach(Path.allCases, id: \.self) { item in
                PathCard(path: item, selected: path == item) { path = item }
            }
        }
    }

    /// The first useful interaction is the same validated engine used in Practice,
    /// not a tutorial imitation. A user can leave without recording a response.
    private var practiceScreen: some View {
        VStack(alignment: .leading, spacing: Space.beside) {
            topBar.padding(.horizontal, Inset.page)
            ScrollView {
                VStack(alignment: .leading, spacing: Space.beside) {
                    Eyebrow("Try it with Pip")
                    Text("Find the words first").typography(.display)
                        .accessibilityAddTraits(.isHeader)
                        .accessibilityFocused($questionFocused)
                    Text("Choose a response. See how it might land. Nothing is recorded or scored.")
                        .typography(.body).foregroundStyle(Palette.inkSecondary)
                    if let session = introSession, let current = session.currentStep {
                        PipBubble(text: current.prompt, mood: RehearsalView.mood(session.expression))
                        switch session.phase {
                        case .responding:
                            ForEach(current.format.choices) { choice in
                                ChoiceRow(title: choice.text, selected: session.selectedChoice?.id == choice.id, path: path) {
                                    introAction(expected: session.token) { try $0.select(choice.id, expected: session.token) }
                                }
                            }
                        case .feedback:
                            if let choice = session.selectedChoice {
                                Text(choice.text).typography(.label)
                            }
                            if let perspective = session.perspective {
                                VStack(alignment: .leading, spacing: Space.tight) {
                                    Eyebrow("How it might land")
                                    Text(perspective).typography(.body)
                                        .fixedSize(horizontal: false, vertical: true)
                                }
                                .padding(Inset.card)
                                .frame(maxWidth: .infinity, alignment: .leading)
                                .background(Palette.goldTint, in: RoundedRectangle(cornerRadius: Metrics.cardRadius))
                            }
                        default: EmptyView()
                        }
                    } else {
                        Text("You can try a rehearsal later in Practice.")
                            .typography(.body).foregroundStyle(Palette.inkSecondary)
                    }
                }
                .padding(.horizontal, Inset.page)
            }
            .scrollBounceBehavior(.basedOnSize)
            VStack(spacing: Space.beside) {
                if let session = introSession {
                    switch session.phase {
                    case .responding:
                        PrimaryButton(title: String(localized: "See how it might land"), path: path) {
                            introAction(expected: session.token) { try $0.submit(expected: session.token) }
                        }
                        .disabled(!session.canSubmit)
                        .opacity(session.canSubmit ? 1 : 0.5)
                    case .feedback:
                        PrimaryButton(title: String(localized: "Continue"), path: path) {
                            introAction(expected: session.token) { try $0.continueAfterFeedback(expected: session.token) }
                            if introSession?.phase == .completed { leavePractice() }
                        }
                        Button("Try another response") {
                            introAction(expected: session.token) { try $0.exploreAnotherResponse(expected: session.token) }
                        }
                        .buttonStyle(SecondaryFillStyle())
                    default:
                        PrimaryButton(title: String(localized: "Continue"), path: path, action: leavePractice)
                    }
                } else {
                    PrimaryButton(title: String(localized: "Continue"), path: path, action: leavePractice)
                }
            }
            .padding(.horizontal, Inset.page)
            .padding(.bottom, Space.close)
        }
    }

    private func introAction(expected: RehearsalSession.Token, _ change: (inout RehearsalSession) throws -> Void) {
        guard step == .practice, var session = introSession, session.token == expected else { return }
        do {
            try change(&session)
            introSession = session
        } catch {
            // Invalid or stale input leaves the current screen unchanged.
        }
    }

    private func enterPractice() {
        guard step == .situation || step == .comingUp else { return }
        introSession = (try? RehearsalLibrary.activationScript(path: path, preferred: situation))
            .map { RehearsalSession(script: $0) }
        move(to: .practice)
    }

    private func leavePractice() {
        guard step == .practice else { return }
        introSession = nil
        move(to: .time)
    }

    private var situationQuestion: some View {
        VStack(alignment: .leading, spacing: Space.beside) {
            PipBubble("Which situation would you like to prepare for first?")
                .accessibilityFocused($questionFocused)
                .padding(.bottom, Space.tight)
            ForEach(PracticeSituation.allCases.filter { RehearsalLibrary.compatibleSituation($0, for: path) != nil }, id: \.self) { item in
                ChoiceRow(title: item.title, selected: situation == item, path: path) {
                    situation = situation == item ? nil : item
                }
            }
            Text("Optional. It shapes the practice ideas you see first on this path.")
                .typography(.caption)
                .foregroundStyle(Palette.inkSecondary)
        }
    }

    private var timeQuestion: some View {
        VStack(alignment: .leading, spacing: Space.beside) {
            PipBubble("How much time do you have on most days?")
                .accessibilityFocused($questionFocused)
                .padding(.bottom, Space.tight)
            TimeOption(bars: 1, title: "2 minutes", detail: "Gentle versions to start",
                       selected: preference == .gentle, path: path) { preference = .gentle }
            TimeOption(bars: 3, title: "5 minutes or more", detail: "Standard steps",
                       selected: preference != .gentle, path: path) { preference = .standard }
            Text("A preference, not a target. You can change any step's version before you start.")
                .typography(.caption)
                .foregroundStyle(Palette.inkSecondary)
        }
    }

    // MARK: Reveal (mockup 10)

    private var reveal: some View {
        VStack(alignment: .leading, spacing: Space.beside) {
            HStack(spacing: Space.beside) {
                Button { move(to: .time) } label: {
                    Image(systemName: "chevron.left")
                        .font(.body.weight(.bold))
                        .frame(width: Metrics.minTapTarget, height: Metrics.minTapTarget)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Back")
                SegmentBar(done: 3, current: 3, path: path)
            }
            .padding(.horizontal, Inset.page)
            ScrollView {
                VStack(alignment: .leading, spacing: Space.peer) {
                    VStack(alignment: .leading, spacing: Space.tight) {
                        Text("Your climb is ready")
                            .typography(.caption).textCase(.uppercase).tracking(0.5)
                            .foregroundStyle(Palette.accent(for: path))
                        Text("\(path.title), one step at a time")
                            .typography(.display)
                            .accessibilityAddTraits(.isHeader)
                            .accessibilityFocused($questionFocused)
                    }
                    if let challenge = firstStep {
                        firstExercise(challenge)
                    }
                    RevealMountain(path: path)
                        .aspectRatio(354 / 250, contentMode: .fit)
                        .clipShape(RoundedRectangle(cornerRadius: Metrics.cardRadius))
                    ViewThatFits(in: .horizontal) {
                        HStack(spacing: Space.close) {
                            stat("60", "steps")
                            stat("8", "camps")
                            stat("1", "step a day")
                        }
                        VStack(spacing: Space.close) {
                            stat("60", "steps")
                            stat("8", "camps")
                            stat("1", "step a day")
                        }
                    }
                    Text("Meet Pip, your courage made visible. Pip grows with every step you take. You can change your path and daily time any time in You.")
                        .typography(.body)
                        .foregroundStyle(Palette.inkSecondary)
                }
                .padding(.horizontal, Inset.page)
            }
            .scrollBounceBehavior(.basedOnSize)
            VStack(spacing: Space.beside) {
                PrimaryButton(title: String(localized: "Start step 1"), path: path) { finish(startNow: true) }
                    .disabled(firstStep?.supports(firstVariant) != true)
                Button("Start later") { finish(startNow: false) }
                    .typography(.button)
                    .foregroundStyle(Palette.inkSecondary)
                    .frame(maxWidth: .infinity, minHeight: Metrics.minTapTarget)
                    .disabled(firstStep == nil)
            }
            .padding(.horizontal, Inset.page)
            .padding(.bottom, Space.close)
        }
    }

    private func firstExercise(_ challenge: Challenge) -> some View {
        VStack(alignment: .leading, spacing: Space.beside) {
            Eyebrow("Your first step")
            Text(challenge.title).typography(.cardTitle)
                .accessibilityIdentifier("onboarding.firstExerciseTitle")
            versionChoices(challenge)
            if let instruction = challenge.text(for: firstVariant) {
                Text(instruction).typography(.body)
                    .fixedSize(horizontal: false, vertical: true)
                    .accessibilityIdentifier("onboarding.firstExerciseInstruction")
            }
            if otherFirstExercise != nil {
                Button("Show me the other exercise") {
                    useOtherFirstExercise.toggle()
                    firstGuess = nil
                    if firstStep?.supports(firstVariant) != true {
                        firstVariant = preference == .gentle && firstStep?.supports(.gentle) == true ? .gentle : .standard
                    }
                }
                .typography(.button)
                .foregroundStyle(Palette.accent(for: path))
                .frame(minHeight: Metrics.minTapTarget)
                .accessibilityIdentifier("onboarding.swapFirstExercise")
            }
            VStack(alignment: .leading, spacing: Space.beside) {
                Text("How nervous are you?").typography(.label)
                NervesScale(selection: $firstGuess, path: path)
                Text("Optional. Only for you, to compare afterwards.")
                    .typography(.caption).foregroundStyle(Palette.inkSecondary)
            }
            .padding(.vertical, Space.close)
            Text("Practise only in a safe, appropriate setting. You can change or stop the step later.")
                .typography(.caption).foregroundStyle(Palette.inkSecondary)
        }
        .padding(Inset.card)
        .frame(maxWidth: .infinity, alignment: .leading)
        .cardSurface()
    }

    /// The versions side by side, not in a menu: a menu always opens in the system font.
    private func versionChoices(_ challenge: Challenge) -> some View {
        let variants = [Variant.standard, .gentle, .alternative].filter { challenge.supports($0) }
        return ViewThatFits(in: .horizontal) {
            HStack(spacing: Space.close) { ForEach(variants, id: \.self) { versionChip($0) } }
            VStack(alignment: .leading, spacing: Space.close) { ForEach(variants, id: \.self) { versionChip($0) } }
        }
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Exercise version")
        .accessibilityIdentifier("onboarding.exerciseVersion")
    }

    private func versionChip(_ variant: Variant) -> some View {
        let on = variant == firstVariant
        return Button {
            guard firstVariant != variant else { return }
            firstVariant = variant
            firstGuess = nil
        } label: {
            Text(variant.title).typography(.caption).fontWeight(.heavy)
                .fixedSize(horizontal: false, vertical: true)
                .padding(.horizontal, Inset.chip)
                .frame(minHeight: Metrics.minTapTarget)
                .chipSurface(on, path: path)
        }
        .buttonStyle(PressableButtonStyle())
        .accessibilityAddTraits(on ? .isSelected : [])
    }

    private func stat(_ value: String, _ label: LocalizedStringKey) -> some View {
        VStack(alignment: .leading, spacing: Space.tight) {
            Text(value).typography(.title)
            Text(label).typography(.caption).foregroundStyle(Palette.inkSecondary)
        }
        .padding(.horizontal, Inset.chip).padding(.vertical, Inset.row)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Palette.card, in: RoundedRectangle(cornerRadius: Metrics.chipCardRadius))
    }

    private var offeredFirstExercise: Challenge? { model.curriculum?.offered(path: path, day: 1, seed: exerciseSeed) }
    private var otherFirstExercise: Challenge? {
        guard let first = offeredFirstExercise else { return nil }
        return model.curriculum?.candidates(path: path, day: 1).first { $0.id != first.id }
    }
    private var firstStep: Challenge? { useOtherFirstExercise ? otherFirstExercise : offeredFirstExercise }

    // MARK: Navigation

    private func advance() {
        guard !model.busy else { return }
        switch step {
        case .welcome: move(to: .comingUp)
        case .comingUp, .event, .making: break
        case .path: move(to: .situation)
        case .situation: enterPractice()
        case .practice: leavePractice()
        case .time: enterReveal()
        case .reveal: finish(startNow: true)
        }
    }

    private func skip() {
        switch step {
        case .path: move(to: .situation)
        case .situation: situation = nil; enterPractice()
        case .practice: leavePractice()
        case .time: preference = .standard; enterReveal()
        default: advance()
        }
    }

    private func back() {
        switch step {
        case .path: move(to: .comingUp)
        case .situation: move(to: .path)
        case .practice: introSession = nil; move(to: comingUp == nil ? .situation : .comingUp)
        case .time: move(to: comingUp == nil ? .situation : .comingUp)
        default: break
        }
    }

    private func move(to next: SetupStep) {
        guard next != step else { return }
        withAnimation(Motion.change(reduceMotion)) { step = next }
    }

    private func enterReveal() {
        guard step == .time else { return }
        firstGuess = nil
        firstVariant = preference == .gentle && firstStep?.supports(.gentle) == true ? .gentle : .standard
        move(to: made ? .reveal : .making)
    }

    /// The previewed version and setup are persisted together, or nothing is saved.
    private func finish(startNow: Bool) {
        guard step == .reveal, !saving, !model.busy, let preview = firstStep,
              preview.supports(firstVariant) else { return }
        saving = true
        let variant = firstVariant, useOther = useOtherFirstExercise
        Task {
            await model.finishOnboarding(path: path, situation: situation, preference: preference,
                                         exerciseSeed: exerciseSeed, preview: preview, variant: variant, startNow: startNow, expected: startNow ? firstGuess : nil, useOtherExercise: useOther)
            saving = false
        }
    }

}

// MARK: - Parts

/// Three rounded segments: filled, in progress, still to come (mockup 9).
struct SegmentBar: View {
    let done: Int
    let current: Int
    let path: Path
    var total = 3
    var label: LocalizedStringKey = "Setup progress"
    var body: some View {
        HStack(spacing: Space.close) {
            ForEach(0..<total, id: \.self) { index in
                Capsule()
                    .fill(index < done ? Palette.fill(for: path)
                          : index == current ? Palette.fill(for: path).opacity(0.4) : Palette.hairline)
                    .frame(height: 8)
            }
        }
        // A 44 pt tall element for VoiceOver; the drawn bar stays 8 pt.
        .frame(minHeight: Metrics.minTapTarget)
        .contentShape(Rectangle())
        .accessibilityElement()
        .accessibilityLabel(label)
        .accessibilityValue("Part \(min(done + 1, total)) of \(total)")
    }
}

/// Pip beside a speech bubble with a tail at the bottom left (mockups 20, 21).
struct PipBubble: View {
    let text: String
    var mood: PipView.Mood = .happy
    init(_ text: LocalizedStringResource) { self.text = String(localized: text) }
    init(text: String, mood: PipView.Mood = .happy) { self.text = text; self.mood = mood }
    var body: some View {
        HStack(alignment: .bottom, spacing: Space.beside) {
            PipView(size: PipSize.small, mood: mood, idle: false)
            TypewriterText(text: text)
                .typography(.button)
                .fixedSize(horizontal: false, vertical: true)
                .padding(.horizontal, Inset.button).padding(.vertical, Inset.row)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(Palette.card, in: UnevenRoundedRectangle(
                    topLeadingRadius: Metrics.bubbleRadius, bottomLeadingRadius: Metrics.bubbleTailRadius,
                    bottomTrailingRadius: Metrics.bubbleRadius, topTrailingRadius: Metrics.bubbleRadius))
                .accessibilityAddTraits(.isHeader)
        }
    }
}

/// Selected means: path ring + tint + filled check (DESIGN.md one system).
struct SelectionMark: View {
    let selected: Bool
    let path: Path
    /// Grows with the text, up to a size that leaves the words their room.
    @ScaledMetric(relativeTo: .body) private var scaled: CGFloat = 22
    private var size: CGFloat { min(scaled, 34) }
    var body: some View {
        ZStack {
            if selected {
                Circle().fill(Palette.fill(for: path))
                Image(systemName: "checkmark").resizable().scaledToFit().fontWeight(.black)
                    .foregroundStyle(Palette.onAction).frame(width: size * 0.48)
            } else {
                Circle().strokeBorder(Palette.disabledMark, lineWidth: Stroke.selected)
            }
        }
        .frame(width: size, height: size)
        .accessibilityHidden(true)
    }
}

struct SelectableCard<Content: View>: View {
    let selected: Bool
    let path: Path
    let action: () -> Void
    @ViewBuilder var content: Content
    var body: some View {
        Button(action: action) {
            content
                .padding(.horizontal, Inset.button).padding(.vertical, Inset.row)
                .frame(maxWidth: .infinity, minHeight: 56, alignment: .leading)
                .foregroundStyle(Palette.ink)
                .choiceSurface(selected, path: path)
                .contentShape(RoundedRectangle(cornerRadius: Metrics.chipCardRadius))
        }
        .buttonStyle(PressableButtonStyle())
        .accessibilityAddTraits(selected ? .isSelected : [])
    }
}

private struct PathCard: View {
    let path: Path
    let selected: Bool
    let action: () -> Void
    var body: some View {
        SelectableCard(selected: selected, path: path, action: action) {
            HStack(spacing: Space.beside) {
                Circle().fill(Palette.fill(for: path)).frame(width: 14, height: 14)
                    .frame(width: 44, height: 44)
                    .background(selected ? Palette.card : Palette.tint(for: path),
                                in: RoundedRectangle(cornerRadius: Metrics.iconTileRadius + 2))
                    .accessibilityHidden(true)
                VStack(alignment: .leading, spacing: Space.tight) {
                    Text(path.title).typography(.cardTitle)
                    Text(path.summary).typography(.caption).foregroundStyle(Palette.inkSecondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
                Spacer(minLength: 0)
                SelectionMark(selected: selected, path: path)
            }
        }
    }
}

struct ChoiceRow: View {
    let title: String
    let selected: Bool
    let path: Path
    var note: String?
    let action: () -> Void
    var body: some View {
        SelectableCard(selected: selected, path: path, action: action) {
            HStack(spacing: Space.beside) {
                SelectionMark(selected: selected, path: path)
                Text(title).typography(.button)
                Spacer(minLength: 0)
                if let note { Text(note).typography(.label).foregroundStyle(Palette.goldText) }
            }
        }
    }
}

private struct TimeOption: View {
    let bars: Int
    let title: LocalizedStringKey
    let detail: LocalizedStringKey
    let selected: Bool
    let path: Path
    let action: () -> Void
    var body: some View {
        SelectableCard(selected: selected, path: path, action: action) {
            HStack(spacing: Space.beside) {
                HStack(alignment: .bottom, spacing: 2) {  // design-lint: ignore -- gap inside a drawn signal-bars glyph
                    ForEach(0..<4, id: \.self) { index in
                        Capsule().fill(index < bars ? Palette.fill(for: path) : Palette.hairline)
                            .frame(width: 4, height: CGFloat(6 + index * 4))
                    }
                }
                .frame(width: 22, height: 18, alignment: .bottom)
                .accessibilityHidden(true)
                VStack(alignment: .leading, spacing: Space.tight) {
                    Text(title).typography(.button)
                    Text(detail).typography(.caption).foregroundStyle(Palette.inkSecondary)
                }
                Spacer(minLength: 0)
                SelectionMark(selected: selected, path: path)
            }
        }
    }
}

/// The reveal card: one mountain, a switchback trail with seven stops, a flag and Pip at the start.
private struct RevealMountain: View {
    let path: Path
    var body: some View {
        GeometryReader { geometry in
            let s = geometry.size.width / 354
            ZStack(alignment: .topLeading) {
                Canvas { context, size in
                    func p(_ x: CGFloat, _ y: CGFloat) -> CGPoint { CGPoint(x: x * s, y: y * s) }
                    context.fill(SwiftUI.Path(CGRect(origin: .zero, size: size)), with: .color(Palette.skyTop))
                    context.fill(SwiftUI.Path(ellipseIn: CGRect(x: 262 * s, y: 18 * s, width: 68 * s, height: 68 * s)),
                                 with: .color(Palette.sun))
                    func tri(_ a: CGPoint, _ b: CGPoint, _ c: CGPoint, _ color: Color) {
                        var shape = SwiftUI.Path(); shape.move(to: a); shape.addLine(to: b); shape.addLine(to: c); shape.closeSubpath()
                        context.fill(shape, with: .color(color))
                    }
                    tri(p(177, 34), p(-20, 250), p(177, 250), Palette.ridgeNear)
                    tri(p(177, 34), p(374, 250), p(177, 250), Palette.ridgeFar)
                    let turns: [(CGFloat, CGFloat)] = [(60, 232), (262, 212), (96, 190), (246, 168), (116, 146),
                                                       (226, 124), (140, 104), (204, 84), (177, 56)]
                    var trail = SwiftUI.Path()
                    trail.move(to: p(turns[0].0, turns[0].1))
                    for t in turns.dropFirst() { trail.addLine(to: p(t.0, t.1)) }
                    let road = StrokeStyle(lineWidth: 13 * s, lineCap: .round, lineJoin: .round)
                    context.stroke(trail.offsetBy(dx: 0, dy: 3 * s), with: .color(Palette.roadCurb), style: road)
                    context.stroke(trail, with: .color(Palette.road), style: road)
                    for t in turns.dropFirst().dropLast() {
                        let stop = SwiftUI.Path(ellipseIn: CGRect(x: (t.0 - 9) * s, y: (t.1 - 4) * s, width: 18 * s, height: 8 * s))
                        context.fill(stop, with: .color(Palette.stone))
                        context.stroke(stop, with: .color(Palette.hairline), lineWidth: Stroke.hairline)
                    }
                    var pole = SwiftUI.Path(); pole.move(to: p(177, 56)); pole.addLine(to: p(177, 36))
                    context.stroke(pole, with: .color(Palette.goldText), lineWidth: 2 * s)
                    tri(p(177, 36), p(188, 40), p(177, 44), Palette.gold)
                    context.fill(SwiftUI.Path(ellipseIn: CGRect(x: 46 * s, y: 227 * s, width: 28 * s, height: 10 * s)),
                                 with: .color(Palette.gold))
                }
                PipView(size: 58 * s, part: .whole)
                    .position(x: 60 * s, y: 212 * s)
                Text("You start here")
                    .typography(.caption)
                    .foregroundStyle(Palette.inkSecondary)
                    .dynamicTypeSize(.large)
                    .position(x: 128 * s, y: 238 * s)
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Your climb: 60 steps over eight camps to the summit. You start at the bottom.")
    }
}
