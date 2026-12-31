import SwiftUI

/// What they'd like to get easier decides the way in (DESIGN.md 24). With a day in mind it gets its own
/// climb (`EventSetupView`); otherwise the first step starts right away (`FirstSessionView`).
private enum SetupStep { case welcome, friend, goal, dated, event, first }

struct OnboardingView: View {
    let model: AppModel
    @State private var step: SetupStep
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
    /// Their answer; everything else follows from it.
    @State private var goal: PracticeSituation?
    /// The step a friend asked them along for: it answers the questions, and waits on the climb after.
    @State private var friendStep: Challenge?
    @State private var showingSupport = false

    /// The answer to "is there a day for it?", picked but not yet acted on.
    @State private var plan: SetupStep?

    private var first: FirstStep? { goal.flatMap { model.curriculum?.firstStep(for: $0) } }
    private var path: Path { first?.step.path ?? .social }

    /// Opens where they stopped, if iOS closed the app during setup.
    init(model: AppModel) {
        self.model = model
        let kept = model.place.setup
        _goal = State(initialValue: kept?.goal)
        let friendStep = kept?.friendStep.flatMap { model.curriculum?.shared(StepInvite(stepID: $0)) }
        _friendStep = State(initialValue: friendStep)
        _plan = State(initialValue: kept?.start.map { $0 == .event ? .event : .first })
        _step = State(initialValue: kept.map {
            if friendStep != nil, $0.start == nil { return .friend }
            if $0.goal.dateQuestion == nil { return .first }
            return switch $0.start {
            case .event: .event
            case .first: .first
            case nil: .dated
            }
        } ?? .welcome)
    }

    var body: some View {
        ZStack {
            switch step {
            // A screen fading out takes no taps, so a quick second tap can't land on it.
            case .welcome: welcome.transition(.opacity).allowsHitTesting(step == .welcome)
            case .friend:
                if let friendStep {
                    FriendStepView(step: friendStep, second: model.curriculum?.isSecond(friendStep) ?? false, path: friendStep.path,
                                   note: "First, Pip shows you a line to say. It takes a minute.",
                                   action: String(localized: "I'm in"), onAction: { move(to: .first) },
                                   quiet: "Show me something easier", onQuiet: { move(to: .goal) })
                        .transition(.opacity).allowsHitTesting(step == .friend)
                }
            case .goal: goalQuestion.transition(.opacity).allowsHitTesting(step == .goal)
            case .dated: dateQuestion.transition(.opacity).allowsHitTesting(step == .dated)
            case .event:
                if let goal {
                    EventSetupView(model: model, situation: goal, path: path, exerciseSeed: exerciseSeed) { move(to: .dated) }
                        .transition(.opacity).allowsHitTesting(step == .event)
                }
            case .first:
                if let first {
                    FirstSessionView(model: model, first: first, exerciseSeed: exerciseSeed, friendStep: friendStep) {
                        move(to: friendStep != nil ? .friend : first.situation.dateQuestion == nil ? .goal : .dated)
                    }
                        .transition(.opacity).allowsHitTesting(step == .first)
                }
            }
        }
        .foregroundStyle(Palette.ink)
        .background(Palette.ground.ignoresSafeArea())
        .tint(Palette.accent(for: path))
        .disabled(model.busy || inspectingBackup)
        .onChange(of: step) { _, _ in questionFocused = true }
        .onChange(of: model.climbRequest?.id, initial: true) { _, _ in openInvite() }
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
                // Its stones and flag answer a touch but have no names: one picture, as on the Climb.
                .accessibilityElement(children: .ignore)
                .accessibilityLabel("Trail")
                .accessibilityAddTraits(.isImage)
                .accessibilityIdentifier("trailScene")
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
                        Text("Try one small thing with Pip now. It takes about two minutes.")
                            .typography(.body)
                            .foregroundStyle(Palette.inkSecondary)
                        VStack(alignment: .leading, spacing: Space.beside) {
                            promise(.practice, "Practise the words before you need them")
                            promise(.lock, "Private, saved on this iPhone")
                            promise(.tent, "No deadlines, no streak punishment")
                        }
                        .padding(.top, Space.tight)
                        PrimaryButton(title: String(localized: "Get started"), path: path) { move(to: .goal) }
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

    // MARK: Two questions (boards 206 and 207)

    private var goalQuestion: some View {
        AskPage(done: 0, total: 3, path: path, onBack: { move(to: .welcome) }, mood: .happy, pipSize: PipSize.medium, closer: true,
                next: .init(ready: goal != nil) { goOn() }) {
            AnyView(Text("What would you like to get easier?").typography(.display).accessibilityAddTraits(.isHeader))
        } answers: {
            AnswerList(options: (model.curriculum?.firstSteps ?? []).map { ($0.situation, $0.situation.goal) }, selected: goal, path: path, moves: false) {
                guard goal != $0 else { return }
                goal = $0
                plan = nil
            }
            // The one that helps with most of the others.
            QuietButton(title: "I'm not sure yet") { goal = .conversation; plan = nil; goOn() }
        }
    }

    private func goOn() { move(to: goal?.dateQuestion == nil ? .first : .dated) }

    private var dateQuestion: some View {
        AskPage(done: 1, total: 3, path: path, onBack: { move(to: .goal) }, mood: .happy,
                next: .init(ready: plan != nil) { if let plan { move(to: plan) } }) {
            AnyView(Text(goal?.dateQuestion ?? "").typography(.display).accessibilityAddTraits(.isHeader))
        } answers: {
            AnswerList(options: [(SetupStep.event, String(localized: "Yes, on a certain day")), (.first, String(localized: "No, I just want to practise"))],
                       details: [.event: String(localized: "Pip plans one small step a day up to it"), .first: String(localized: "Start with one line, right now")],
                       selected: plan, path: path, moves: false) { plan = $0 }
        }
    }

    /// A friend's link opens on that step, unless they're already past the questions.
    private func openInvite() {
        guard case .friend(let invite) = model.climbRequest?.kind else { return }
        guard step != .first, step != .event, let shared = model.curriculum?.shared(invite) else { model.clearRequest(); return }
        model.clearRequest()
        friendStep = shared
        goal = RehearsalLibrary.situation(for: shared)
        move(to: .friend)
    }

    // MARK: Navigation

    private func move(to next: SetupStep) {
        guard next != step else { return }
        // Going back to the goal means it's still open; the answers after it go with it.
        switch next {
        case .welcome, .goal:
            friendStep = nil
            model.place.startSetup(nil)
        case .friend: model.place.startSetup(goal.map { .init(goal: $0, friendStep: friendStep?.id) })
        case .dated: model.place.startSetup(goal.map { .init(goal: $0) })
        case .event: model.place.startSetup(goal.map { .init(goal: $0, start: .event) })
        case .first: model.place.startSetup(goal.map { .init(goal: $0, start: .first, friendStep: friendStep?.id) })
        }
        withAnimation(Motion.change(reduceMotion)) { step = next }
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
    /// `.small` on a short screen with a long list.
    @Environment(\.controlSize) private var controlSize
    var body: some View {
        let snug = controlSize == .small
        Button(action: action) {
            content
                .padding(.horizontal, Inset.button).padding(.vertical, snug ? Space.close : Inset.row)
                .frame(maxWidth: .infinity, minHeight: snug ? 48 : 56, alignment: .leading)
                .foregroundStyle(Palette.ink)
                .choiceSurface(selected, path: path)
                .contentShape(RoundedRectangle(cornerRadius: Metrics.chipCardRadius))
        }
        .buttonStyle(PressableButtonStyle())
        .accessibilityAddTraits(selected ? .isSelected : [])
    }
}

struct ChoiceRow: View {
    let title: String
    let selected: Bool
    let path: Path
    var note: String?
    var detail: String?
    let action: () -> Void
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    var body: some View {
        // Very large words need the whole row; the outline and tint still show what's chosen.
        let large = dynamicTypeSize.isAccessibilitySize
        let layout = large ? AnyLayout(VStackLayout(alignment: .leading, spacing: Space.tight)) : AnyLayout(HStackLayout(spacing: Space.beside))
        SelectableCard(selected: selected, path: path, action: action) {
            layout {
                if !large { SelectionMark(selected: selected, path: path) }
                VStack(alignment: .leading, spacing: Space.tight) {
                    Text(title).typography(.button)
                    if let detail { Text(detail).typography(.caption).foregroundStyle(Palette.inkSecondary) }
                }
                .multilineTextAlignment(.leading)
                .fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: .infinity, alignment: .leading)
                if let note { Text(note).typography(.label).foregroundStyle(Palette.goldText) }
            }
        }
    }
}
