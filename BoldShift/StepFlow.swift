import SwiftUI
import PhotosUI
import ImageIO

/// Today's task, from opening to spark (DESIGN.md 30, boards 161–169). One question or one action
/// a page: see it, slide to start, guess; then, back from it, how it felt, light the spark, the result.
enum StepFlow: Identifiable {
    case start
    case finish(Challenge)
    var id: String {
        switch self {
        case .start: "start"
        case .finish(let challenge): "finish-\(challenge.id)"
        }
    }
}

/// "How nervous…", before and after: Pip, the question, four answers, and a quiet way past it.
struct NervesQuestion: View {
    let title: LocalizedStringKey
    let detail: LocalizedStringKey
    let mood: PipView.Mood
    /// The answer from before the step, named beside its row.
    var guess: Nerves?
    let path: Path
    var problem: LocalizedStringKey?
    /// In setup there's a page to go back to instead of one to close.
    var onBack: (() -> Void)?
    var onClose: () -> Void = {}
    let onSkip: () -> Void
    let onChoose: (Nerves) -> Void
    @AccessibilityFocusState private var titleFocused: Bool

    var body: some View {
        VStack(spacing: 0) {
            Group {
                if let onBack { BackButton(action: onBack) } else { CloseButton(action: onClose) }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal, Inset.page)
            .padding(.top, Space.close)
            GeometryReader { geometry in
                ScrollView {
                    VStack(spacing: Space.section) {
                        Spacer(minLength: 0)
                        VStack(spacing: Space.beside) {
                            PipView(size: min(PipSize.large, max(PipSize.medium, geometry.size.height * 0.26)), mood: mood)
                            Text(title).typography(.display).accessibilityAddTraits(.isHeader)
                                .accessibilityFocused($titleFocused)
                            Text(problem ?? detail).typography(.body)
                                .foregroundStyle(problem == nil ? Palette.inkSecondary : Palette.emberText)
                        }
                        .multilineTextAlignment(.center)
                        .fixedSize(horizontal: false, vertical: true)
                        .frame(maxWidth: .infinity)
                        Spacer(minLength: 0)
                        VStack(spacing: Space.beside) {
                            AnswerList(options: Nerves.answers, marked: guess, path: path, onChoose: onChoose)
                            QuietButton(title: "Skip", action: onSkip)
                        }
                    }
                    .padding(.horizontal, Inset.page)
                    .padding(.vertical, Space.close)
                    .frame(minHeight: geometry.size.height)
                }
                .scrollBounceBehavior(.basedOnSize)
            }
        }
        .background(Palette.ground.ignoresSafeArea())
        .foregroundStyle(Palette.ink)
        .onAppear { titleFocused = true }
    }
}

// MARK: - Starting a step

/// The page before a step or a challenge of their own: its scene, a few words, and the slide.
struct TaskPage<Words: View>: View {
    let scene: TaskScene
    var second = false
    let step: Int
    let path: Path
    let saving: Bool
    var slide: LocalizedStringKey = "Slide to start"
    /// The plain button that takes the slide's place at accessibility sizes.
    let start: LocalizedStringKey
    let onStart: () -> Void
    let onClose: () -> Void
    @ViewBuilder let words: Words
    /// 0…1, how far the thumb is along the trail.
    @State private var slid: CGFloat = 0
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(ToastCenter.self) private var toasts

    var body: some View {
        GeometryReader { geometry in
            let height = geometry.size.height + geometry.safeAreaInsets.top + geometry.safeAreaInsets.bottom
            VStack(spacing: 0) {
                ScrollView {
                    VStack(alignment: .leading, spacing: Space.beside) {
                        TaskSceneView(scene: scene, second: second, step: step, going: slid > 0)
                            .frame(height: dynamicTypeSize.isAccessibilitySize ? height * 0.28 : min(height * 0.44, geometry.size.width * 0.96))
                            .animation(Motion.change(reduceMotion), value: slid > 0)
                        words
                            .padding(.horizontal, Inset.page)
                            .opacity(1 - 0.65 * Double(min(1, slid * 3)))
                    }
                    .padding(.bottom, Space.peer)
                }
                .scrollBounceBehavior(.basedOnSize)
                .ignoresSafeArea(edges: .top)
                VStack(spacing: Space.close) {
                    if dynamicTypeSize.isAccessibilitySize {
                        Button(start, action: onStart).buttonStyle(PrimaryFillStyle(path: path))
                    } else {
                        SlideToCommit(title: slide, path: path, progress: $slid, onCommit: onStart)
                    }
                    QuietButton(title: "Not now") {
                        onClose()
                        // End on a kind word, not a closed door.
                        toasts.show(String(localized: "That's okay. Pip will be here when you're ready."))
                    }
                    .opacity(slid > 0 ? 0 : 1)
                }
                .disabled(saving)
                .padding(.horizontal, Inset.page)
                .padding(.bottom, Space.tight)
            }
        }
        .overlay(alignment: .topLeading) {
            CloseButton(action: onClose)
                .padding(.horizontal, Inset.page)
                .padding(.top, Space.close)
                .disabled(saving)
        }
    }
}

/// A text link on the task's page.
struct TaskLink: View {
    let title: LocalizedStringKey
    let path: Path
    let action: () -> Void
    var body: some View {
        Button(action: action) {
            Text(title).typography(.label).underline()
                .multilineTextAlignment(.center)
                .foregroundStyle(Palette.accent(for: path))
                .frame(minHeight: Metrics.minTapTarget)
                .contentShape(Rectangle())
        }
        .buttonStyle(PressableButtonStyle())
    }
}

/// The one gold card on the task's page: a spark and one true line.
struct TrueLine: View {
    let text: LocalizedStringKey
    var body: some View {
        HStack(spacing: Space.beside) {
            SparkleShape().fill(Palette.gold).frame(width: 18, height: 18).accessibilityHidden(true)
            Text(text).typography(.label).foregroundStyle(Palette.ink).fixedSize(horizontal: false, vertical: true)
        }
        .padding(Inset.button)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Palette.goldTint, in: RoundedRectangle(cornerRadius: Metrics.chipCardRadius))
    }
}

extension Encouragement {
    var line: LocalizedStringKey {
        switch self {
        case .lastTwoEasier: "Your last two felt easier than you guessed."
        case .easier(let count): "\(count) steps felt easier than you guessed."
        case .lastEasier: "Your last one felt easier than you guessed."
        case .hardAndDone: "Your last one was hard, and you did it anyway."
        }
    }
}

struct StartStepFlow: View {
    let model: AppModel
    let challenge: Challenge
    let progress: PathProgress
    let preference: StartingPreference
    let today: Int
    let person: Person
    var practisedLine: String?
    /// The rehearsal on this step's subject, named on its row.
    var rehearsalTitle: String?
    /// One when Pip suggests the short rehearsal, three otherwise.
    var rehearsalParts = 3
    /// "Show me the other exercise": every step has two, and starting one settles it.
    var onSwap: (() -> Void)?
    var onRehearse: () -> Void = {}
    /// The step is under way and this page has closed.
    var onStarted: () -> Void = {}
    /// "I already did it": this page closes and the finishing one opens.
    var onFinish: () -> Void = {}
    @Environment(\.dismiss) private var dismiss
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    private enum Page { case task, lesson, guess, started }
    private enum StartSheet: String, Identifiable { case how, easier; var id: String { rawValue } }
    @State private var page = Page.task
    @State private var sheet: StartSheet?
    @State private var rehearses = false
    @State private var chosen: Variant?
    @State private var committed = 0
    @State private var saving = false
    @State private var startTask: Task<Void, Never>?

    private var path: Path { challenge.path }
    private var available: [Variant] { [Variant.gentle, .standard, .alternative].filter { challenge.supports($0) } }
    private var suggestion: VersionSuggestion { progress.suggestion(today: today, preference: preference) }
    private var recommended: Variant { challenge.supports(suggestion.variant) ? suggestion.variant : .standard }
    private var selection: Variant { chosen.flatMap { available.contains($0) ? $0 : nil } ?? profile?.plannedVariant(for: challenge) ?? recommended }

    var body: some View {
        ZStack {
            switch page {
            case .task: task.transition(.opacity)
            case .lesson:
                if let lesson {
                    LessonView(lesson: lesson, path: path, onClose: { show(.task) }) { choice in
                        startTask = Task {
                            await model.chooseLine(choice, for: challenge)
                            show(.task)
                        }
                    }
                    .transition(.opacity)
                }
            case .guess:
                NervesQuestion(title: "How nervous are you?", detail: "Just a guess, only for you.", mood: .nervous, path: path,
                               onClose: leaveStarted, onSkip: { show(.started) }) { guess in
                    startTask = Task {
                        await model.recordGuess(challenge, guess)
                        show(.started)
                    }
                }
                .transition(.opacity)
            case .started:
                StartedPage(title: challenge.title, path: path, onLeave: leaveStarted, onFinish: { onFinish(); dismiss() })
                    .transition(.opacity)
            }
        }
        .foregroundStyle(Palette.ink)
        .background(Palette.ground.ignoresSafeArea())
        .traySheet(item: $sheet, onDismiss: { if rehearses { onRehearse(); dismiss() } }) { current in
            switch current {
            case .how: how
            case .easier: versions
            }
        }
        .haptic(.commit, trigger: committed)
        .sound(.commit, trigger: committed)
    }

    private func show(_ next: Page) { withAnimation(Motion.crossFade) { page = next } }
    private var profile: Profile? { if case .ready(let profile) = model.launch { profile } else { nil } }
    private var lesson: Lesson? { model.curriculum?.lesson(for: challenge) }

    private func leaveStarted() {
        onStarted()
        dismiss()
    }

    /// The native large-text button and the normal slide share the exact same durable start.
    /// The guess comes after it, so leaving that page never loses the start.
    private func commitStart() {
        guard !saving else { return }
        saving = true
        let variant = selection
        startTask = Task {
            let started = await model.begin(challenge, variant: variant)
            saving = false
            guard started else { dismiss(); return }
            committed += 1
            withAnimation(Motion.crossFade) { page = .guess }
        }
    }

    // MARK: The task

    private var task: some View {
        TaskPage(scene: challenge.scene ?? .speak, second: model.curriculum?.isSecond(challenge) ?? false, step: challenge.day, path: path, saving: saving, start: "Start step",
                 onStart: commitStart, onClose: { dismiss() }) { words }
    }

    /// Said above the title, so nobody has to open a tray to see which one they're about to do.
    private var versionName: LocalizedStringKey? {
        switch selection {
        case .standard: nil
        case .gentle: "Gentle version"
        case .alternative: "Private version"
        }
    }

    private var words: some View {
        VStack(alignment: .leading, spacing: Space.peer) {
            VStack(alignment: .leading, spacing: Space.close) {
                if let versionName {
                    Text(versionName).typography(.caption).foregroundStyle(Palette.goldText)
                        .padding(.horizontal, Space.close).padding(.vertical, Space.tight)
                        .background(Palette.goldTint, in: RoundedRectangle(cornerRadius: Metrics.labelRadius))
                        .accessibilityIdentifier("start.version")
                }
                eyebrow.typography(.caption).textCase(.uppercase).tracking(0.5).foregroundStyle(Palette.goldText)
                Text(challenge.title).typography(.display).accessibilityAddTraits(.isHeader)
                    .accessibilityIdentifier("start.title")
                if versionName != nil, let text = challenge.text(for: selection) {
                    Text(text).typography(.body).foregroundStyle(Palette.inkSecondary)
                        .accessibilityIdentifier("start.instruction")
                }
                let links = dynamicTypeSize.isAccessibilitySize
                    ? AnyLayout(VStackLayout(alignment: .leading, spacing: 0)) : AnyLayout(HStackLayout(spacing: Space.peer))
                links {
                    link("How to do it") { sheet = .how }
                    if available.count > 1 {
                        link(selection == .standard ? "Make it easier" : "Other versions") { sheet = .easier }
                    }
                }
            }
            .fixedSize(horizontal: false, vertical: true)
            // One card at most: words to use, the lesson, or one true thing about them.
            if let say = challenge.say {
                SayCard(text: say)
            } else if let practisedLine {
                SayCard(title: "The line you practised", text: practisedLine)
            } else if lesson != nil {
                LessonCard(choice: profile.flatMap { model.curriculum?.chosenLine(for: challenge, profile: $0) }, path: path) { show(.lesson) }
                    .disabled(saving)
            } else if let recall = profile.flatMap({ model.curriculum?.recall(for: challenge, profile: $0) }) {
                KeptCard(title: "You practised this on step \(recall.step)", text: recall.idea)
                    .accessibilityIdentifier("start.recall")
            } else if let line = progress.encouragement?.line {
                TrueLine(text: line).accessibilityIdentifier("start.encouragement")
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private var eyebrow: Text {
        guard let goal = person.goal else { return Text("Step \(challenge.day) of 60") }
        return person.goalNeedsFor ? Text("Step \(challenge.day) · For \(goal)") : Text("Step \(challenge.day) · \(goal)")
    }

    private func link(_ title: LocalizedStringKey, action: @escaping () -> Void) -> some View {
        TaskLink(title: title, path: path, action: action).disabled(saving)
    }

    // MARK: How to do it

    private var how: some View {
        VStack(alignment: .leading, spacing: Space.peer) {
            VStack(alignment: .leading, spacing: Space.beside) {
                Text("How to do it").typography(.title).accessibilityAddTraits(.isHeader)
                Text(challenge.text(for: selection) ?? challenge.description).typography(.body)
                    .accessibilityIdentifier("start.exerciseInstruction")
                if !challenge.proTip.isEmpty {
                    HStack(alignment: .top, spacing: Space.beside) {
                        PipView(size: PipSize.mini)
                        (Text("Pip's tip: ").foregroundStyle(Palette.goldText) + Text(challenge.proTip).foregroundStyle(Palette.ink))
                            .typography(.caption)
                    }
                    .padding(Inset.row)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(Palette.goldTint, in: RoundedRectangle(cornerRadius: Metrics.chipCardRadius))
                }
                Text("Only practise in a safe, appropriate setting. You can stop at any time.")
                    .typography(.caption).foregroundStyle(Palette.inkSecondary)
            }
            .fixedSize(horizontal: false, vertical: true)
            VStack(alignment: .leading, spacing: Space.close) {
                rehearsalRow
                if let onSwap {
                    Button {
                        chosen = nil
                        sheet = nil
                        onSwap()
                    } label: {
                        Label("Show me the other exercise", systemImage: "arrow.left.arrow.right")
                            .typography(.label)
                            .foregroundStyle(Palette.accent(for: path))
                            .frame(minHeight: Metrics.minTapTarget)
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(PressableButtonStyle())
                    .disabled(model.busy)
                }
            }
            Button("Got it") { sheet = nil }.buttonStyle(PrimaryFillStyle(path: path))
        }
    }

    private var rehearsalRow: some View {
        Button { rehearses = true; sheet = nil } label: {
            HStack(spacing: Space.beside) {
                IconTile(kind: .practice, path: path)
                VStack(alignment: .leading, spacing: Space.tight) {
                    Text("Rehearse this with Pip first").typography(.label).foregroundStyle(Palette.ink)
                    Group {
                        if let rehearsalTitle, rehearsalParts == 1 { Text("\(rehearsalTitle) · 1 short part") }
                        else if let rehearsalTitle { Text("\(rehearsalTitle) · \(rehearsalParts) parts") }
                        else { Text("3 short parts. Nothing is recorded.") }
                    }
                    .typography(.caption).foregroundStyle(Palette.inkSecondary)
                }
                Spacer(minLength: 0)
                Image(systemName: "chevron.right").font(.footnote.weight(.bold)).foregroundStyle(Palette.disabledMark)
                    .accessibilityHidden(true)
            }
            .padding(Inset.row)
            .background(Palette.ground, in: RoundedRectangle(cornerRadius: Metrics.chipCardRadius))
            .contentShape(Rectangle())
        }
        .buttonStyle(PressableButtonStyle())
    }

    // MARK: Make it easier

    private var versions: some View {
        VStack(alignment: .leading, spacing: Space.peer) {
            VStack(alignment: .leading, spacing: Space.tight) {
                Text("Choose your version").typography(.title).accessibilityAddTraits(.isHeader)
                Text(suggestionReason ?? "Each one counts in full.").typography(.body).foregroundStyle(Palette.inkSecondary)
            }
            .fixedSize(horizontal: false, vertical: true)
            VStack(spacing: Space.beside) {
                ForEach(available, id: \.self) { variant in
                    VersionOption(variant: variant, path: path, detail: challenge.text(for: variant),
                                  selected: variant == selection, suggested: variant == recommended) {
                        withAnimation(Motion.choose(reduceMotion)) { chosen = variant }
                    }
                }
            }
            .haptic(.choose, trigger: chosen)
            Button("Done") { sheet = nil }.buttonStyle(PrimaryFillStyle(path: path))
        }
    }

    /// Why Pip suggests this version, in plain words; nothing when there's nothing to explain.
    private var suggestionReason: LocalizedStringKey? {
        guard recommended == suggestion.variant else { return nil }
        return switch suggestion.reason {
        case .returning: "Welcome back. Start gentle; there's nothing to catch up on."
        case .returningPrivate: "Welcome back. You can keep practising privately. There's nothing to catch up on."
        case .continuingChoice: "Pip kept the version you chose. You can change it if today calls for something different."
        case .feltHard: "The last step felt too hard, so Pip suggests the gentle version. You can pick any."
        case .feltNervous: "You said the last step felt very nerve-racking. A gentle version is here if you want it."
        case .recentHard: "You rated a recent step too hard. You can try the gentle version today."
        case .feltEasy: "The last two felt easy, so Pip suggests the full step."
        case .dailyTime: "You chose 2 minutes a day, so this is the short version."
        case .gentleGoingWell: "Gentle is going well. The full step is here if you want it."
        case .stayingGentle: "Your last step was gentle, so Pip keeps this one gentle too."
        case .stayingPrivate: "You chose private practice last time. You can keep that version or choose another."
        case .privateGoingWell: "Private practice is going well. A small real-life step is here if you want it."
        case .usual: nil
        }
    }
}

/// One selectable version: ring + tint + filled check when selected (DESIGN.md 9).
private struct VersionOption: View {
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    let variant: Variant
    let path: Path
    /// The version's own instruction from the curriculum, when it has one.
    var detail: String?
    let selected: Bool
    let suggested: Bool
    let action: () -> Void

    private var summary: String {
        if let detail, !detail.isEmpty { return detail }
        switch variant {
        case .standard: return String(localized: "The full step, as described above")
        case .gentle: return String(localized: "A smaller, softer version")
        case .alternative: return String(localized: "Rehearse it on your own first")
        }
    }

    var body: some View {
        Button(action: action) {
            HStack(spacing: Space.beside) {
                ZStack {
                    Circle().strokeBorder(selected ? .clear : Palette.disabledMark, lineWidth: Stroke.selected)
                    if selected {
                        Circle().fill(Palette.fill(for: path))
                        Image(systemName: "checkmark").font(.caption.weight(.black)).foregroundStyle(Palette.onAction)
                    }
                }
                .frame(width: 22, height: 22)
                VStack(alignment: .leading, spacing: Space.tight) {
                    HStack(spacing: Space.close) {
                        Text(variant.title).typography(.button)
                        if suggested {
                            Text("Suggested").typography(.caption)
                                .foregroundStyle(Palette.goldText)
                                .padding(.horizontal, Space.close).padding(.vertical, Space.tight)
                                .background(Palette.goldTint, in: Capsule())
                        }
                    }
                    Text(summary).typography(.caption).foregroundStyle(Palette.inkSecondary)
                        .lineLimit(dynamicTypeSize.isAccessibilitySize ? nil : 3).fixedSize(horizontal: false, vertical: true)
                }
                Spacer(minLength: 0)
            }
            .padding(.horizontal, Inset.button).padding(.vertical, Inset.row)
            .foregroundStyle(Palette.ink)
            .choiceSurface(selected, path: path)
        }
        .buttonStyle(PressableButtonStyle())
        .accessibilityAddTraits(selected ? .isSelected : [])
    }
}

/// Read-only, optional system cue for the active attempt in Climb. Turning it on says what shows.
struct StepCueControl: View {
    let model: AppModel
    let challenge: Challenge
    @Environment(PrivacyLock.self) private var privacy
    @Environment(ToastCenter.self) private var toasts

    var body: some View {
        if !privacy.enabled, let key = model.activityKey {
            let enabled = model.stepActivity.activeKey == key
            SideButton(title: "Lock Screen", symbol: enabled ? "checkmark" : "iphone") {
                Task {
                    await model.setStepActivity(!enabled, for: challenge)
                    guard !enabled, model.stepActivity.activeKey == key else { return }
                    toasts.show(String(localized: "On your Lock Screen: only the title and step number"))
                }
            }
            .accessibilityLabel(enabled ? "Remove from Lock Screen" : "Keep on Lock Screen")
            .disabled(model.stepActivity.busy || model.busy)
            .task { await model.reconcileStepActivity() }
        }
    }
}

/// A step or a challenge of their own has started, and the doing is up to them. Without this page
/// the flow just closed, and something that had only begun looked finished.
struct StartedPage: View {
    let title: String
    let path: Path
    let onLeave: () -> Void
    let onFinish: () -> Void
    @AccessibilityFocusState private var titleFocused: Bool

    var body: some View {
        GeometryReader { geometry in
            ScrollView {
                VStack(spacing: Space.section) {
                    Spacer(minLength: 0)
                    VStack(spacing: Space.beside) {
                        PipView(size: min(PipSize.large, max(PipSize.medium, geometry.size.height * 0.26)), mood: .determined)
                        Text("Now it's your turn").typography(.display).accessibilityAddTraits(.isHeader)
                            .accessibilityFocused($titleFocused)
                            .accessibilityIdentifier("started.title")
                        Text("Come back and tell Pip when it's done.")
                            .typography(.body).foregroundStyle(Palette.inkSecondary)
                    }
                    .multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
                    VStack(alignment: .leading, spacing: Space.tight) {
                        Text("Doing it now").typography(.caption).textCase(.uppercase).tracking(0.5).foregroundStyle(Palette.goldText)
                        Text(title).typography(.cardTitle)
                    }
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(Inset.card)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(Palette.goldTint, in: RoundedRectangle(cornerRadius: Metrics.chipCardRadius))
                    .accessibilityElement(children: .combine)
                    Spacer(minLength: 0)
                    VStack(spacing: Space.close) {
                        Button("Okay, I'm going", action: onLeave).buttonStyle(PrimaryFillStyle(path: path))
                        QuietButton(title: "I already did it", action: onFinish)
                    }
                }
                .padding(.horizontal, Inset.page)
                .padding(.vertical, Space.close)
                .frame(maxWidth: .infinity, minHeight: geometry.size.height)
            }
            .scrollBounceBehavior(.basedOnSize)
        }
        .onAppear { titleFocused = true }
    }
}

/// Slide to commit (adapted from aaronLab/Unlocker): starting a real-world step is a deliberate
/// gesture, not a stray tap. The groove is a piece of the trail, and its stones light under the
/// thumb. VoiceOver and Switch Control get a plain activate action.
struct SlideToCommit: View {
    let title: LocalizedStringKey
    let path: Path
    @Binding var progress: CGFloat
    let onCommit: () -> Void
    // GestureState resets on system cancellation as well as on a normal lift.
    @GestureState private var translation: CGFloat? = nil
    @State private var done = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.isEnabled) private var enabled
    private let knob = Metrics.slideKnob
    private static let stoneGap: CGFloat = 46

    var body: some View {
        GeometryReader { geometry in
            let travel = max(0, geometry.size.width - knob - Metrics.slideTrackInset * 2)
            let offset = done ? travel : min(max(0, translation ?? 0), travel)
            let moving = offset > 0
            ZStack(alignment: .leading) {
                Capsule().fill(Palette.track(for: path))
                Capsule().fill(LinearGradient(colors: [Palette.pipLight, Palette.pipGlow], startPoint: .leading, endPoint: .trailing))
                    .frame(width: knob + Metrics.slideTrackInset * 2 + offset)
                    .opacity(moving ? 1 : 0)
                stones(upTo: offset + knob / 2, width: geometry.size.width)
                    .opacity(moving ? 1 : 0)
                Text(title).typography(.button).foregroundStyle(Palette.onTrack(for: path))
                    .frame(maxWidth: .infinity)
                    .padding(.leading, knob)
                    .opacity(moving ? 0 : 1)
                Circle().fill(Palette.action(for: path))
                    .overlay {
                        Image(systemName: done ? "checkmark" : "chevron.right.2")
                            .font(.body.weight(.heavy)).foregroundStyle(Palette.onAction)
                    }
                    .frame(width: knob, height: knob)
                    .background { Circle().fill(Palette.pipGlow.opacity(moving ? 0.55 : 0)).padding(-Space.close) }
                    .padding(Metrics.slideTrackInset)
                    .offset(x: offset)
                    .gesture(
                        DragGesture(coordinateSpace: .global)
                            .updating($translation) { value, state, transaction in
                                guard enabled, !done else { return }
                                transaction.animation = nil
                                state = value.translation.width
                            }
                            .onChanged { value in
                                // Held at the very end: they've arrived, so nobody waits there for something to happen.
                                guard enabled, !done, travel > 0, value.translation.width >= travel else { return }
                                done = true
                                onCommit()
                            }
                            .onEnded { value in
                                // Use the actual release position, never projected momentum:
                                // an accidental flick must not start a real-world exercise.
                                guard enabled, !done, travel > 0,
                                      value.translation.width > travel * Metrics.slideCommitFraction else { return }
                                done = true
                                onCommit()
                            }
                    )
            }
            .animation(reduceMotion || translation != nil || done ? nil : Motion.snappy, value: offset)
            .onChange(of: travel > 0 ? offset / travel : 0) { _, new in
                withAnimation(translation == nil ? Motion.change(reduceMotion) : nil) { progress = new }
            }
        }
        .frame(height: knob + Metrics.slideTrackInset * 2)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text(title))
        .accessibilityAddTraits(.isButton)
        .accessibilityAction {
            guard enabled, !done else { return }
            done = true
            onCommit()
        }
    }

    private func stones(upTo lit: CGFloat, width: CGFloat) -> some View {
        Canvas { context, size in
            for index in 0..<max(0, Int((width - knob) / Self.stoneGap)) {
                let x = knob + CGFloat(index) * Self.stoneGap
                let y = size.height / 2 + (index.isMultiple(of: 2) ? -3 : 3)
                context.fill(SwiftUI.Path(ellipseIn: CGRect(x: x - 12, y: y - 5.5, width: 24, height: 11)),
                             with: .color(x < lit ? Palette.gold : Palette.stone))
            }
        }
        .allowsHitTesting(false)
    }
}

// MARK: - Finishing a step

/// What was done: a step of the climb, or something they chose themselves.
enum FinishSubject {
    case step(Challenge)
    case own(PersonalPractice)
    var scene: TaskScene {
        switch self {
        case .step(let challenge): challenge.scene ?? .speak
        case .own(let item): item.scene
        }
    }
    var title: String {
        switch self {
        case .step(let challenge): challenge.title
        case .own(let item): item.fullTitle
        }
    }
    var isFromFriend: Bool { if case .own(let item) = self { item.isFromFriend } else { false } }
    /// Nil for their own: it isn't one of the sixty.
    var day: Int? { if case .step(let challenge) = self { challenge.day } else { nil } }
}

struct FinishStepFlow: View {
    let model: AppModel
    let subject: FinishSubject
    let path: Path
    /// Steps done before this one.
    let completedBefore: Int
    /// The version they chose when starting, so the gentle version is honoured as such.
    var variant: Variant? = nil
    /// What they answered to "How nervous are you?" before starting.
    var guess: Nerves? = nil
    /// Sparks before this one: earlier steps and brave moments.
    let sparksBefore: Int
    /// The oldest note from earlier steps, echoed back when a camp is reached.
    var earlierNote: (step: Int, text: String)? = nil
    /// Camp names by number (index 0 is Camp 1).
    var campNames: [String] = []
    /// The very first step on any path: its words are about the first spark (boards 122 and 123).
    var isFirst = false
    /// The first step during setup: nothing is saved yet, and there's no climb to go back to.
    struct Setup {
        let did: String
        /// A line for a real date was already a guess and a proof: its spark needs no holding.
        var lightsAtOnce = false
        let onBack: () -> Void
        /// Setup and the finished step, in one write.
        let save: (Nerves?) async -> Bool
    }
    var setup: Setup?
    var onFinished: () -> Void = {}
    /// "See what's next", after the look back at Camp 1. Nil when there's nothing to buy.
    var onPlans: (() -> Void)?
    /// "Add another one", after a challenge of their own.
    var onAnother: (() -> Void)?
    @Environment(\.dismiss) private var dismiss
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    private enum Page { case felt, hold, result, flag(Int), lookBack }
    /// Tomorrow has two exercises to choose from, back on the trail.
    @State private var choosesNext = false
    /// The first spark says what's theirs now and what comes next.
    @State private var keptLine: String?
    @State private var tomorrow: String?
    /// On the first day the next step is open right away.
    @State private var opensToday = false
    /// Day 1 beside today, at the first camp only.
    @State private var lookBack: LookBack?
    @State private var page = Page.felt
    @State private var felt: Nerves?
    /// Said once, after a hard one: Pip suggests the gentle version next time.
    @State private var tooHard = false
    @State private var timesPractised = 0
    @State private var saving = false
    @State private var saveFailed = false
    @State private var lighting = false
    /// 1…5 while the button is held; each is a firmer tap.
    @State private var pulse = 0
    /// Short touches on the hold button: the first gets a hint, the second lights it anyway.
    @State private var shortHolds = 0
    @State private var burst = 0
    @State private var sparks = 0
    @State private var daysInARow = 0
    /// Steps that felt easier than guessed, this one included.
    @State private var easierCount = 0
    /// They asked a friend to do this one too: telling them comes first.
    @State private var tellsFriend = false
    private enum Sheet: String, Identifiable { case telling, memory; var id: String { rawValue } }
    @State private var sheet: Sheet?
    @State private var memorySaved = false
    /// What was true when the flow opened; the parent's values move on once the step is saved.
    @State private var opened: Opened?
    private struct Opened { let count: Int, sparks: Int, guess: Nerves?, isFirst: Bool, variant: Variant? }

    private var first: Bool { opened?.isFirst ?? isFirst }
    private var guessed: Nerves? { opened == nil ? guess : opened?.guess }

    var body: some View {
        ZStack {
            switch page {
            case .felt:
                NervesQuestion(title: setup != nil ? "How did that feel?" : guessed == nil ? "How nervous were you?" : "How nervous were you, really?",
                               detail: setup != nil ? "Only for you. It helps Pip choose tomorrow's size." : "Tap one, and that's it.", mood: .relieved, guess: guessed, path: path,
                               problem: saveFailed ? "That couldn't be saved. Your progress is safe; try again." : nil,
                               onBack: setup?.onBack, onClose: { dismiss() }, onSkip: { finish(nil) }) { finish($0) }
                    .disabled(saving)
                    .transition(.opacity)
            case .hold, .result:
                spark.transition(.opacity)
            case .flag(let camp):
                CampFlagView(model: model, path: path, camp: camp, onDone: afterFlag).transition(.opacity)
            case .lookBack:
                if let lookBack { LookBackPage(model: model, look: lookBack, path: path, moment: shareMoment, onPlans: onPlans.map { open in { onFinished(); open(); dismiss() } }) { leave() } .transition(.opacity) }
            }
            if !reduceMotion, case .camp = celebration {
                ConfettiBurst(trigger: burst, colors: [Palette.gold, Palette.fill(for: path), Palette.pipGlow, Palette.accent(for: path)])
                    .ignoresSafeArea()
                    .allowsHitTesting(false)
            }
        }
        .foregroundStyle(Palette.ink)
        .background(Palette.ground.ignoresSafeArea())
        .signatureHaptic(.spark, trigger: burst) { _, new in new > 0 && (celebration == .gentle || celebration == .bright) }
        .signatureHaptic(.camp, trigger: burst) { _, new in
            guard new > 0, case .camp = celebration else { return false }
            return true
        }
        .sound(.spark, trigger: burst) { _, new in
            guard new > 0 else { return false }
            if case .camp = celebration { return false }
            return true
        }
        .sound(.camp, trigger: burst) { _, new in
            guard new > 0, case .camp = celebration else { return false }
            return true
        }
        .haptic(.finishSoftly, trigger: burst) { _, new in new > 0 && celebration == .steady }
        .sheet(item: $sheet) { current in
            switch current {
            case .telling:
                ShareSheet(items: [String(localized: "I did it: “\(subject.title)”. How did yours go?")]) { sent in
                    sheet = nil
                    guard sent else { return }
                    friendTold()
                    withAnimation(Motion.change(reduceMotion)) { tellsFriend = false }
                }
                .presentationDetents([.medium, .large])
            case .memory:
                if case .step(let challenge) = subject {
                    MemoryEditor(model: model, path: path, challengeID: challenge.id) { memorySaved = true }
                }
            }
        }
        .onAppear {
            guard opened == nil else { return }
            opened = Opened(count: completedBefore, sparks: sparksBefore, guess: guess, isFirst: isFirst, variant: variant)
        }
    }

    private func leave() {
        onFinished()
        if setup == nil { dismiss() }
    }

    // MARK: What happened

    /// The moment matches how the step felt, not one canned animation.
    private enum Celebration: Equatable {
        /// Every seventh step: the big burst and a line from their own journal.
        case camp(Int)
        /// Harder than guessed, or very nervous: a warm glow, no flying sparks.
        case steady
        /// The gentle version: full credit.
        case gentle
        case bright
    }

    private var celebration: Celebration {
        let count = (opened?.count ?? completedBefore) + 1
        if subject.day != nil, count % 7 == 0 && count <= 56 { return .camp(count / 7) }
        if felt == .very || outcome == .harder { return .steady }
        return opened?.variant == .gentle ? .gentle : .bright
    }

    private var outcome: NerveCheck.Outcome? {
        guard let guessed, let felt else { return nil }
        return NerveCheck(step: subject.day ?? 0, guess: guessed, felt: felt).outcome
    }

    /// The step is saved here, with the answer, before the spark is lit: closing the app loses nothing.
    private func finish(_ answer: Nerves?) {
        guard !saving else { return }
        saving = true
        saveFailed = false
        felt = answer
        Task {
            let saved = if let setup { await setup.save(answer) } else {
                switch subject {
                case .step(let challenge): await model.complete(challenge, felt: answer)
                case .own(let item): await model.finishOwnChallenge(id: item.id, felt: answer)
                }
            }
            guard saved else {
                saving = false
                saveFailed = true
                return
            }
            sparks = opened?.sparks ?? sparksBefore
            if let profile = model.savedProfile {
                daysInARow = model.daysInARow(for: profile)
                let progress = profile.progress(for: path)
                easierCount = progress.easierCount
                if case .step(let challenge) = subject, let skill = challenge.skill {
                    timesPractised = model.curriculum?.timesPractised(skill, profile: profile) ?? 0
                }
                if first, case .step(let challenge) = subject {
                    keptLine = model.curriculum?.chosenLine(for: challenge, profile: profile)
                    tomorrow = model.curriculum?.resolved(profile: profile, path: path, day: progress.completedCount + 1)?.title
                    opensToday = model.day(for: profile).map { profile.hasOneMore(on: path, today: $0) } ?? false
                }
                if subject.day != nil {
                    choosesNext = model.curriculum?.asksForNext(profile: profile, path: path) ?? false
                    lookBack = progress.completedCount == 7 ? progress.lookBack : nil
                }
            }
            tellsFriend = switch subject {
            case .step(let challenge): model.place.askedStep == challenge.id
            case .own(let item): item.isFromFriend
            }
            saving = false
            if setup?.lightsAtOnce == true {
                page = .hold
                light()
            } else {
                withAnimation(Motion.crossFade) { page = .hold }
            }
        }
    }

    private func light() {
        guard case .hold = page else { return }
        withAnimation(Motion.finish(reduceMotion)) { page = .result; lighting = false }
        burst += 1
        withAnimation(Motion.change(reduceMotion)) { sparks = (opened?.sparks ?? sparksBefore) + 1 }
        AccessibilityNotification.Announcement(String(localized: "Spark lit")).post()
    }

    // MARK: The spark

    /// One page for both: hold, Pip lights up, and the result settles in underneath.
    private var spark: some View {
        VStack(spacing: 0) {
            ScrollView {
                VStack(spacing: Space.beside) {
                    if !isLit {
                        Text(subject.day.map { "Step \($0), done" } ?? (subject.isFromFriend ? "With your friend, done" : "Your own challenge, done"))
                            .typography(.caption).textCase(.uppercase).tracking(0.5)
                            .foregroundStyle(Palette.goldText)
                        Text(first ? "Light your first spark" : "Light today's spark").typography(.display)
                            .multilineTextAlignment(.center)
                            .accessibilityAddTraits(.isHeader)
                    }
                    ring
                    if !isLit {
                        Text(shortHolds > 0 ? "Keep your finger on the button a little longer." : courageLine)
                            .typography(.cardTitle).multilineTextAlignment(.center)
                            .fixedSize(horizontal: false, vertical: true)
                    } else {
                        result
                    }
                }
                .frame(maxWidth: .infinity)
                .padding(.horizontal, Inset.page)
                .padding(.top, !isLit ? Space.section : Space.beside)
                .padding(.bottom, Space.beside)
            }
            .scrollBounceBehavior(.basedOnSize)
            VStack(spacing: Space.close) {
                if !isLit {
                    holdButton
                } else {
                    if tellsFriend {
                        PrimaryButton(title: String(localized: "Tell my friend"), path: path) { sheet = .telling }
                        QuietButton(title: onward) { friendTold(); goOn() }
                    } else {
                        Button(onward, action: goOn).buttonStyle(PrimaryFillStyle(path: path))
                        if setup == nil { memoryLink }
                    }
                }
            }
            .padding(.horizontal, Inset.page)
            .padding(.bottom, Space.tight)
        }
        .background {
            LinearGradient(colors: [Palette.skyTop, Palette.goldTint], startPoint: .top, endPoint: .bottom).ignoresSafeArea()
        }
    }

    private var onward: LocalizedStringKey {
        flagCamp != nil ? "Make your flag" : lookBack != nil ? "See how far you've come" : first && choosesNext && !opensToday ? "Pick tomorrow's" : setup != nil ? "See my climb" : "Back to my climb"
    }
    /// The flag comes first: what they did is celebrated before anything is offered.
    private func goOn() {
        if let flagCamp { withAnimation(Motion.crossFade) { page = .flag(flagCamp) } } else { afterFlag() }
    }
    private func afterFlag() {
        if lookBack != nil { withAnimation(Motion.crossFade) { page = .lookBack } } else { leave() }
    }

    /// The camp just reached, when there are words of theirs to put on its flag and it has none yet.
    private var flagCamp: Int? {
        guard case .camp(let camp) = celebration, let profile = model.savedProfile,
              profile.campFlag(path: path, camp: camp) == nil,
              !CampFlag.suggestions(from: profile.campNotes(path: path, camp: camp)).isEmpty else { return nil }
        return camp
    }
    private var shareMoment: ShareMoment {
        let count = (opened?.count ?? completedBefore) + 1
        return ShareMoment(count: count, step: subject.title)
    }
    private var isLit: Bool { if case .hold = page { false } else { true } }
    /// The step they asked a friend to do is settled. A friend's step has nothing waiting.
    private func friendTold() { if case .step = subject { model.place.asked(nil) } }

    /// Smaller once lit: the result underneath is what's new.
    private var ringSize: CGFloat { isLit ? 172 : 220 }
    private static let ringWidth: CGFloat = 7

    private var ring: some View {
        let lit = isLit
        return ZStack {
            Circle().fill(RadialGradient(colors: [Palette.pipGlow.opacity(0.6), Palette.pipGlow.opacity(0)],
                                         center: .center, startRadius: 10, endRadius: ringSize * 0.68))
                .padding(-ringSize * 0.18)
                .opacity(lit || lighting ? 1 : 0)
            Circle().fill(Palette.card.opacity(0.45))
            Circle().stroke(Palette.pipLight, lineWidth: Self.ringWidth) // design-lint: ignore -- the burning ring is artwork, not an outline
            Circle().trim(from: 0, to: lit || lighting ? 1 : 0)
                .stroke(Palette.gold, style: StrokeStyle(lineWidth: Self.ringWidth, lineCap: .round))
                .rotationEffect(.degrees(-90))
            // Behind Pip, over the ring and well past it. Nothing flies after a hard one.
            if celebration != .steady { SparkBurst(trigger: burst, size: ringSize, delay: 0.02, reach: 1.7) }
            TouchPip(size: ringSize * 0.66, mood: !lit ? .happy : celebration == .steady ? .relieved : .celebrating,
                     moment: celebration == .steady ? .calm : .proud)
                .allowsHitTesting(lit)
                .scaleEffect(lit && !reduceMotion && celebration != .steady ? 1.08 : 1)
        }
        .frame(width: ringSize, height: ringSize)
        .padding(.vertical, isLit ? Space.tight : Space.section)
        .haptic(.commit, trigger: lighting) { _, new in new }
        .haptic(.rising(pulse), trigger: pulse) { _, new in new > 0 }
        .task(id: lighting) {
            guard lighting else { pulse = 0; return }
            for next in 1...5 {
                do { try await Task.sleep(for: .seconds(Motion.lightDuration / 6)) } catch { return }
                pulse = next
            }
        }
    }

    private var courageLine: LocalizedStringKey {
        switch opened?.variant ?? variant {
        case .alternative: "You practised it. That's how it starts."
        case .gentle: "A smaller step still counts in full."
        case .standard where firstStep != nil, nil where firstStep != nil: "You said it. That took courage."
        case .standard, nil:
            switch subject.scene {
            case .notice: subject.day == nil ? "You did what you kept putting off." : "You took a moment for this. That counts."
            case .call: "You made the call. That took courage."
            case .message: "You sent it. That took courage."
            case .ask: "You asked. That took courage."
            case .talk: "You said it. That took courage."
            case .speak: "You used your voice. That took courage."
            case .decline: "You stood by it. That took courage."
            }
        }
    }

    private var holdButton: some View {
        let shape = RoundedRectangle(cornerRadius: Metrics.chipCardRadius)
        return Text(lighting ? "Keep holding" : "Hold to light it")
            .typography(.button)
            .foregroundStyle(Palette.onGold)
            .frame(maxWidth: .infinity, minHeight: Metrics.holdHeight)
            .background {
                Palette.pipLight.overlay {
                    Palette.pipGlow.scaleEffect(x: lighting ? 1 : 0, anchor: .leading)
                }
            }
            .clipShape(shape)
            .background { shape.fill(Palette.pipGlow.opacity(lighting ? 0.35 : 0)).padding(-Space.close) }
            .contentShape(shape)
            .onLongPressGesture(minimumDuration: Motion.lightDuration, maximumDistance: 80) {
                light()
            } onPressingChanged: { pressing in
                guard !isLit else { return }
                withAnimation(pressing ? Motion.light : Motion.release) { lighting = pressing }
                guard !pressing else { return }
                // Nobody gets stuck here: a second short touch counts.
                if shortHolds > 0 { light() } else { withAnimation(Motion.change(reduceMotion)) { shortHolds = 1 } }
            }
            .accessibilityElement(children: .ignore)
            .accessibilityLabel("Hold to light it")
            .accessibilityAddTraits(.isButton)
            .accessibilityAction { light() }
    }

    // MARK: The result

    private var result: some View {
        VStack(spacing: Space.beside) {
            // Without a guess the headline already says "Your first spark is lit".
            if !first || outcome != nil {
                HStack(spacing: Space.close) {
                    SparkleShape().fill(Palette.gold).frame(width: 16, height: 16).accessibilityHidden(true)
                    Text(first ? "Your first spark" : sparks == 1 ? "1 spark" : "\(sparks) sparks").typography(.label).foregroundStyle(Palette.goldText)
                        .contentTransition(reduceMotion ? .opacity : .numericText(value: Double(sparks)))
                    if let days = daysInARowText(daysInARow) {
                        Text(days).typography(.caption).foregroundStyle(Palette.inkSecondary)
                            .accessibilityIdentifier("success.days")
                    }
                }
                .padding(.horizontal, Inset.chip).padding(.vertical, Space.close)
                .background(Palette.card, in: Capsule())
            }
            VStack(spacing: Space.close) {
                if case .camp(let number) = celebration {
                    Text("Camp \(number) reached").typography(.caption).textCase(.uppercase).tracking(0.5)
                        .foregroundStyle(Palette.goldText)
                }
                headline.typography(.display).accessibilityAddTraits(.isHeader)
                Text(did ?? detail).typography(.body).foregroundStyle(Palette.inkSecondary)
            }
            .multilineTextAlignment(.center)
            .fixedSize(horizontal: false, vertical: true)
            VStack(spacing: first ? Space.beside : Space.peer) {
                if tellsFriend {
                    VStack(alignment: .leading, spacing: Space.tight) {
                        Text(subject.isFromFriend ? "Your friend asked you along" : "You asked a friend along").typography(.cardTitle)
                        Text("Tell them you did it, and ask how theirs went.").typography(.body).foregroundStyle(Palette.inkSecondary)
                    }
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(Inset.card)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .cardSurface()
                    .accessibilityElement(children: .combine)
                }
                if let guessed, let felt { NervesSlide(guess: guessed, felt: felt, path: path) }
                if case .step(let challenge) = subject, let skill = challenge.skill {
                    SkillRow(skill: skill, times: timesPractised)
                    if first {
                        if let keptLine { KeptCard(title: "Yours to use", text: keptLine).accessibilityIdentifier("result.line") }
                        if let tomorrow, opensToday || !choosesNext { ahead(tomorrow) }
                    } else if felt == .very || outcome == .harder { hardLink(challenge) }
                }
                if case .camp = celebration, let earlierNote { echo(earlierNote) }
            }
            .padding(.top, Space.close)
        }
        .transition(.opacity)
    }

    /// The next step by name: the first reason to come back.
    private func ahead(_ title: String) -> some View {
        VStack(spacing: Space.tight) {
            Group {
                if opensToday { Text(firstStep == nil ? "Next" : "Your next step builds on this.") }
                else { Text(firstStep == nil ? "Tomorrow" : "Tomorrow builds on this.") }
            }
            .typography(.label)
            Text(title).typography(.body).foregroundStyle(Palette.inkSecondary)
        }
        .multilineTextAlignment(.center)
        .fixedSize(horizontal: false, vertical: true)
        .padding(.top, Space.close)
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("result.tomorrow")
    }

    /// One of the first steps from setup, also when it's done later on the climb.
    private var firstStep: FirstStep? {
        if case .step(let challenge) = subject { model.curriculum?.firstStep(id: challenge.id) } else { nil }
    }
    private var did: LocalizedStringKey? {
        (setup?.did ?? firstStep?.did(opened?.variant ?? variant ?? .standard)).map { "\($0)" }
    }

    private var headline: Text {
        if case .own(let item) = subject { return Text(item.doneTitle) }
        let day = subject.day ?? 0
        if case .camp(let number) = celebration {
            let name = campNames[safe: number - 1] ?? ""
            return name.isEmpty ? Text("Step \(day), done.") : Text(name)
        }
        return switch outcome {
        case .better: Text("Easier than you guessed")
        case .harder: Text("You did it anyway")
        case .asGuessed: Text("Just as you guessed")
        case nil: first && felt == .very ? Text("You did it anyway") : first ? Text("Your first spark is lit") : Text("Step \(day), done.")
        }
    }

    private var detail: LocalizedStringKey {
        if subject.day == nil {
            return switch outcome {
            case .better: "Easier than you guessed."
            case .harder: "Harder than you guessed, and you did it anyway."
            case .asGuessed: "Just as you guessed. You knew, and you did it."
            case nil: subject.isFromFriend ? "You said yes, and you did it." : "You picked it, and you did it."
            }
        }
        if subject.day == 60 { return "You reached the end of this climb. Every step counts." }
        if first { return "Pip will keep this one. You'll see it again at Camp 1." }
        if case .camp = celebration { return "Seven steps of courage, and Pip is brighter for every one." }
        switch outcome {
        case .better:
            return easierCount > 1 ? "That's \(easierCount) times now." : "You were braver than your guess."
        case .harder: return "Harder than you guessed. That one counts too."
        case .asGuessed: return "You knew, and you did it."
        case nil:
            return opened?.variant == .gentle ? "The gentle version counts in full. You showed up."
                : "That took courage. Your next step opens tomorrow."
        }
    }

    /// Only after a hard one. It changes the version Pip suggests, never what was earned.
    @ViewBuilder private func hardLink(_ challenge: Challenge) -> some View {
        if tooHard {
            Text("Thanks. Pip will suggest a smaller one next time.").typography(.label).foregroundStyle(Palette.inkSecondary)
                .multilineTextAlignment(.center)
                .frame(minHeight: Metrics.minTapTarget)
        } else {
            TaskLink(title: "This one was too hard", path: path) {
                Task {
                    guard await model.rate(path: path, id: challenge.id, rating: .hard) else { return }
                    withAnimation(Motion.crossFade) { tooHard = true }
                    AccessibilityNotification.Announcement(String(localized: "Thanks. Pip will suggest a smaller one next time.")).post()
                }
            }
        }
    }

    /// Proof of growth in their own words.
    private func echo(_ note: (step: Int, text: String)) -> some View {
        VStack(alignment: .leading, spacing: Space.tight) {
            Text("Back on Step \(note.step), you wrote:").typography(.caption).foregroundStyle(Palette.inkSecondary)
            Text("“\(note.text)”").typography(.label).fixedSize(horizontal: false, vertical: true)
            // At the first camp a page of its own says it.
            if lookBack == nil { Text("Look how far you've come.").typography(.caption).foregroundStyle(Palette.goldText) }
        }
        .padding(Inset.row)
        .frame(maxWidth: .infinity, alignment: .leading)
        .cardSurface()
        .accessibilityElement(children: .combine)
    }

    @ViewBuilder private var memoryLink: some View {
        if subject.day == nil {
            if let onAnother {
                Button(action: onAnother) {
                    Text("Add another one").typography(.label).foregroundStyle(Palette.accent(for: path))
                        .frame(maxWidth: .infinity, minHeight: Metrics.minTapTarget)
                        .contentShape(Rectangle())
                }
                .buttonStyle(PressableButtonStyle())
            }
        } else if memorySaved {
            Label("Saved with this step", systemImage: "checkmark")
                .typography(.label).foregroundStyle(Palette.inkSecondary)
                .frame(minHeight: Metrics.minTapTarget)
        } else {
            Button { sheet = .memory } label: {
                Label("Add a photo or note", systemImage: "camera")
                    .typography(.label).foregroundStyle(Palette.accent(for: path))
                    .frame(maxWidth: .infinity, minHeight: Metrics.minTapTarget)
                    .contentShape(Rectangle())
            }
            .buttonStyle(PressableButtonStyle())
        }
    }
}

/// The guess and how it was, on one line from calm to very nervous: the spark slides from one to the other.
private struct NervesSlide: View {
    let guess: Nerves
    let felt: Nerves
    let path: Path
    @State private var arrived = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    var body: some View {
        Group {
            if dynamicTypeSize.isAccessibilitySize {
                NervesComparison(guess: guess, felt: felt, path: path).padding(.horizontal, Inset.card)
            } else {
                VStack(spacing: Space.tight) {
                    line.frame(height: 40)
                    HStack(alignment: .top, spacing: 0) {
                        ForEach(Nerves.allCases, id: \.self) { value in
                            VStack(spacing: 0) {
                                Text(value.short).typography(.label)
                                    .foregroundStyle(value == felt ? Palette.ink : Palette.inkSecondary)
                                Text(value == felt ? "It was" : value == guess ? "Guess" : " ").typography(.caption)
                                    .foregroundStyle(value == felt ? Palette.goldText : Palette.inkSecondary)
                            }
                            .frame(maxWidth: .infinity)
                        }
                    }
                }
            }
        }
        .padding(.vertical, Inset.row)
        .frame(maxWidth: .infinity, alignment: .leading)
        .cardSurface()
        .accessibilityElement(children: .ignore)
        .accessibilityAddTraits(.isStaticText)
        .accessibilityLabel("Your guess: \(guess.long). Really: \(felt.long).")
        .accessibilityIdentifier("result.comparison")
        .task {
            // After the ring has closed, so there's one thing to watch at a time.
            do { try await Task.sleep(for: .seconds(0.5)) } catch { return }
            withAnimation(reduceMotion ? Motion.crossFade : Motion.walk) { arrived = true }
        }
    }

    private var line: some View {
        GeometryReader { geometry in
            let column = geometry.size.width / CGFloat(Nerves.allCases.count)
            let spot = { (value: Nerves) in column * (CGFloat(value.rawValue) + 0.5) }
            let y = geometry.size.height / 2
            let at = arrived ? spot(felt) : spot(guess)
            ZStack {
                Capsule().fill(Palette.hairline).frame(width: column * 3, height: 6).position(x: geometry.size.width / 2, y: y)
                Capsule().fill(Palette.gold.opacity(0.5)).frame(width: abs(at - spot(guess)), height: 6)
                    .position(x: (at + spot(guess)) / 2, y: y)
                ForEach(Nerves.allCases, id: \.self) { value in
                    Circle().fill(Palette.disabledMark).frame(width: 12, height: 12).position(x: spot(value), y: y)
                }
                Circle().fill(Palette.card).strokeBorder(Palette.disabledMark, lineWidth: Stroke.selected)
                    .frame(width: 22, height: 22).position(x: spot(guess), y: y)
                Circle().fill(Palette.gold)
                    .overlay { SparkleShape().fill(Palette.pipWhite).padding(Space.close) }
                    .frame(width: 32, height: 32).position(x: at, y: y)
            }
        }
    }
}

// MARK: - A photo or a note

/// Opened from the result, for the days someone wants to keep more than the spark.
/// The step is already saved; this only adds to it.
private struct MemoryEditor: View {
    let model: AppModel
    let path: Path
    let challengeID: Int
    let onSaved: () -> Void
    @Environment(\.dismiss) private var dismiss
    @State private var note = ""
    @State private var pickedItem: PhotosPickerItem?
    @State private var photo: UIImage?
    @State private var showingCamera = false
    @State private var photoFailed = false
    @State private var photoTask: Task<Void, Never>?
    @State private var photoRequest = InteractionRequest()
    @State private var saving = false
    @State private var saveFailed = false
    @State private var discarding = false
    @FocusState private var noteFocused: Bool
    /// A picked photo still loading: Save waits for it, so it is never silently dropped.
    private var loadingPhoto: Bool { photoRequest.isActive }
    private var unsaved: KeptPlace.WordsKey { .note(path, challengeID) }
    private var trimmed: String { note.trimmingCharacters(in: .whitespacesAndNewlines) }
    private var tooLong: Bool { note.utf8.count > 16_384 }
    private var hasExtras: Bool { photo != nil || loadingPhoto || !trimmed.isEmpty }

    var body: some View {
        VStack(spacing: 0) {
            ScrollView {
                VStack(alignment: .leading, spacing: Space.beside) {
                    CloseButton { if hasExtras { discarding = true } else { dismiss() } }.disabled(saving)
                    Text("Keep a memory").typography(.display).accessibilityAddTraits(.isHeader)
                    Text("A photo of where it happened, or a line about how it felt. Saved on this iPhone.")
                        .typography(.body).foregroundStyle(Palette.inkSecondary).fixedSize(horizontal: false, vertical: true)
                    picture
                    if photoFailed {
                        problem("That photo couldn't be added. It may still be downloading from iCloud; try again or choose another.")
                    }
                    TextField("What happened? How did it feel?", text: $note, axis: .vertical)
                        .typography(.body)
                        .lineLimit(3...6)
                        .focused($noteFocused)
                        .accessibilityIdentifier("finish.note")
                        .submitLabel(.done)
                        // Return finishes the note (a line, not an essay) and brings the button back.
                        .onChange(of: note) { _, new in
                            if new.hasSuffix("\n") { note = String(new.dropLast()); noteFocused = false }
                            else { model.place.keep(new, for: unsaved) }
                        }
                        .padding(Inset.row)
                        .background(Palette.card, in: RoundedRectangle(cornerRadius: Metrics.optionRadius))
                        .overlay(RoundedRectangle(cornerRadius: Metrics.optionRadius).strokeBorder(Palette.hairline, lineWidth: Stroke.hairline))
                }
                .padding(.horizontal, Inset.page)
                .padding(.vertical, Space.peer)
                .disabled(saving)
            }
            .scrollBounceBehavior(.basedOnSize)
            .scrollDismissesKeyboard(.interactively)
            if !noteFocused {
                VStack(spacing: Space.close) {
                    if saveFailed { problem("That couldn't be saved. Your step is safe; try again.") }
                    if tooLong { problem("Your note is too long. Shorten it to save it.") }
                    Button(saving ? "Saving…" : loadingPhoto ? "Adding your photo…" : "Save") { save() }
                        .buttonStyle(PrimaryFillStyle(path: path))
                        .disabled(saving || loadingPhoto || tooLong || !hasExtras)
                }
                .padding(.horizontal, Inset.page)
                .padding(.bottom, Space.close)
            }
        }
        .foregroundStyle(Palette.ink)
        .background(Palette.ground.ignoresSafeArea())
        .presentationBackground(Palette.ground)
        .interactiveDismissDisabled(saving || hasExtras)
        .onChange(of: pickedItem) { _, item in load(item) }
        .onAppear { if note.isEmpty { note = model.place.words(for: unsaved) ?? "" } }
        .onDisappear { cancelPhotoLoad() }
        .fullScreenCover(isPresented: $showingCamera) {
            CameraPicker { image in photo = image }.ignoresSafeArea()
        }
        .alert("Leave without saving?", isPresented: $discarding) {
            Button("Leave", role: .destructive) { model.place.forget(unsaved); dismiss() }
            Button("Stay", role: .cancel) {}
        } message: { Text("Your note and photo haven't been saved. The step itself is.") }
    }

    private func problem(_ text: LocalizedStringKey) -> some View {
        Text(text).typography(.caption).foregroundStyle(Palette.emberText).fixedSize(horizontal: false, vertical: true)
    }

    @ViewBuilder private var picture: some View {
        if loadingPhoto {
            ProgressView()
                .frame(maxWidth: .infinity).frame(height: 220)
                .background(Palette.cardMuted, in: RoundedRectangle(cornerRadius: Metrics.cardRadius))
                .accessibilityLabel("Adding your photo")
            Button("Cancel photo") { cancelPhotoLoad() }.buttonStyle(SecondaryFillStyle())
        } else if let photo {
            Color.clear.frame(height: 220)
                .overlay { Image(uiImage: photo).resizable().scaledToFill() }
                .clipShape(RoundedRectangle(cornerRadius: Metrics.cardRadius))
                .accessibilityElement()
                .accessibilityLabel("Your photo")
                .overlay(alignment: .topTrailing) {
                    CloseButton(label: "Remove photo", overPhoto: true) { self.photo = nil }.padding(Space.close)
                }
        } else {
            HStack(spacing: Space.beside) {
                PhotosPicker(selection: $pickedItem, matching: .images) {
                    Label("Choose photo", systemImage: "photo.on.rectangle")
                }
                .buttonStyle(SecondaryFillStyle())
                if UIImagePickerController.isSourceTypeAvailable(.camera) {
                    Button { showingCamera = true } label: { Label("Take photo", systemImage: "camera") }
                        .buttonStyle(SecondaryFillStyle())
                }
            }
        }
    }

    private func save() {
        guard !saving else { return }
        saving = true
        saveFailed = false
        noteFocused = false
        Task {
            let data = photo.flatMap(FinishStepFlow.jpeg)
            // Keep what they made available for retry if encoding or saving fails.
            let saved = (photo == nil || data != nil) && !(data == nil && trimmed.isEmpty)
                ? await model.addMemory(path: path, id: challengeID, note: trimmed, photo: data) : false
            saving = false
            guard saved else { saveFailed = true; return }
            model.place.forget(unsaved)
            onSaved()
            dismiss()
        }
    }

    private func load(_ item: PhotosPickerItem?) {
        guard let item else { return }
        photoTask?.cancel()
        let request = photoRequest.begin()
        photoFailed = false
        photoTask = Task {
            guard !Task.isCancelled, photoRequest.accepts(request) else { return }
            let data = try? await item.loadTransferable(type: Data.self)
            guard !Task.isCancelled, photoRequest.accepts(request) else { return }
            if let data, let image = FinishStepFlow.preview(data) { photo = image }
            else { photoFailed = true }
            photoRequest.finish(request)
            pickedItem = nil
            photoTask = nil
        }
    }

    private func cancelPhotoLoad() {
        photoRequest.cancel()
        photoTask?.cancel()
        photoTask = nil
        pickedItem = nil
    }
}

extension FinishStepFlow {
    /// Downsample picked HEIC/JPEG/PNG without inflating a full-resolution frame.
    /// Reject very large/invalid inputs and leave the optional memory empty for retry.
    static func preview(_ data: Data) -> UIImage? {
        guard data.count <= 64 * 1024 * 1024,
              let source = CGImageSourceCreateWithData(data as CFData, [kCGImageSourceShouldCache: false] as CFDictionary),
              let properties = CGImageSourceCopyPropertiesAtIndex(source, 0, nil) as? [CFString: Any],
              let width = (properties[kCGImagePropertyPixelWidth] as? NSNumber)?.intValue,
              let height = (properties[kCGImagePropertyPixelHeight] as? NSNumber)?.intValue,
              (1...16000).contains(width), (1...16000).contains(height), width * height <= 100_000_000,
              let image = CGImageSourceCreateThumbnailAtIndex(source, 0, [
                  kCGImageSourceCreateThumbnailFromImageAlways: true,
                  kCGImageSourceCreateThumbnailWithTransform: true,
                  kCGImageSourceThumbnailMaxPixelSize: 1600,
                  kCGImageSourceShouldCacheImmediately: true
              ] as CFDictionary) else { return nil }
        return UIImage(cgImage: image)
    }

    /// Pixel-bounded JPEG. The cap keeps a full 180-memory backup portable.
    static func jpeg(_ image: UIImage) -> Data? {
        let longest = max(image.size.width, image.size.height)
        guard longest.isFinite, longest > 0 else { return nil }
        for target in [CGFloat(1600), 1200, 900, 640, 320] {
            let scale = min(1, target / longest)
            let size = CGSize(width: max(1, (image.size.width * scale).rounded(.down)), height: max(1, (image.size.height * scale).rounded(.down)))
            let format = UIGraphicsImageRendererFormat()
            format.scale = 1
            format.opaque = true
            let resized = UIGraphicsImageRenderer(size: size, format: format).image { _ in
                image.draw(in: CGRect(origin: .zero, size: size))
            }
            for quality in [CGFloat(0.75), 0.55, 0.35] {
                if let data = resized.jpegData(compressionQuality: quality),
                   data.count <= ProgressStore.maximumNewPhotoBytes { return data }
            }
        }
        return nil
    }
}

/// The camera, for a photo of the moment (the camera-picker idea; Apple's PhotosPicker covers the library).
struct CameraPicker: UIViewControllerRepresentable {
    let onImage: (UIImage) -> Void
    @Environment(\.dismiss) private var dismiss

    func makeUIViewController(context: Context) -> UIImagePickerController {
        let picker = UIImagePickerController()
        picker.sourceType = .camera
        picker.delegate = context.coordinator
        return picker
    }
    func updateUIViewController(_ controller: UIImagePickerController, context: Context) {}
    func makeCoordinator() -> Coordinator { Coordinator(self) }

    final class Coordinator: NSObject, UIImagePickerControllerDelegate, UINavigationControllerDelegate {
        let parent: CameraPicker
        init(_ parent: CameraPicker) { self.parent = parent }
        func imagePickerController(_ picker: UIImagePickerController, didFinishPickingMediaWithInfo info: [UIImagePickerController.InfoKey: Any]) {
            if let image = info[.originalImage] as? UIImage { parent.onImage(image) }
            parent.dismiss()
        }
        func imagePickerControllerDidCancel(_ picker: UIImagePickerController) { parent.dismiss() }
    }
}

// MARK: - Confetti

/// A one-shot confetti burst for finishing a step (the ShipSwift Canvas + TimelineView pattern):
/// paper pieces fall with drag and flip, in brand colours, and the clock stops when it's over.
/// Callers skip it under Reduce Motion.
struct ConfettiBurst: View {
    let trigger: Int
    let colors: [Color]
    @State private var start: Date?
    var pieces = Motion.campConfettiCount
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    private let duration = Motion.campBurstDuration

    var body: some View {
        TimelineView(.animation(minimumInterval: Motion.celebrationFrameInterval, paused: start == nil)) { context in
            Canvas { canvas, size in
                guard let start, !colors.isEmpty, pieces > 0 else { return }
                let t = context.date.timeIntervalSince(start)
                guard t >= 0, t < duration else { return }
                for index in 0..<pieces { drawPiece(index, time: t, canvas: canvas, size: size) }
            }
        }
        .onChange(of: trigger) { _, new in
            if new > 0 && scenePhase == .active && !reduceMotion && !ProcessInfo.processInfo.isLowPowerModeEnabled { start = .now }
        }
        .task(id: start) {
            guard start != nil else { return }
            do { try await Task.sleep(for: .seconds(duration)) } catch { return }
            guard !Task.isCancelled else { return }
            start = nil
        }
        .onChange(of: scenePhase) { _, phase in if phase != .active { start = nil } }
        .onChange(of: reduceMotion) { _, on in if on { start = nil } }
        .onDisappear { start = nil }
        .accessibilityHidden(true)
    }

    private func drawPiece(_ index: Int, time t: Double, canvas: GraphicsContext, size: CGSize) {
        func random(_ salt: Double) -> Double {
            let x = sin(Double(index) * 12.9898 + salt * 78.233) * 43_758.5453
            return x - x.rounded(.down)
        }
        let width = Double(size.width), height = Double(size.height)
        let left = index % 2 == 0
        let startX = width * (left ? 0.05 : 0.95)
        let speedX = width * (0.08 + 0.6 * random(2)) * (left ? 1 : -1)
        let speedY = -height * (0.5 + 0.9 * random(3))
        let drag = 1.9
        let decay = (1 - exp(-drag * t)) / drag
        let sway = sin(t * (2 + 2 * random(10)) + random(11) * 6) * 14
        let x = startX + speedX * decay + sway
        let fall = height * (0.12 + 0.06 * random(12)) * t
        let gravity = 0.5 * height * 0.05 * t * t
        let y = height * 0.72 + speedY * decay + fall + gravity
        let flip = cos(t * (4 + 6 * random(4)) + random(5) * .pi)
        let spin = Angle.radians(t * (2 + 4 * random(6)) * (random(7) > 0.5 ? 1 : -1))
        let fade = t > duration - 0.6 ? (duration - t) / 0.6 : 1
        var piece = canvas
        piece.opacity = fade
        piece.translateBy(x: CGFloat(x), y: CGFloat(y))
        piece.rotate(by: spin)
        piece.scaleBy(x: 1, y: CGFloat(max(0.15, abs(flip))))
        let color = colors[Int(random(13) * Double(colors.count)) % colors.count]
        let w = CGFloat(8 + 6 * random(8)), h = CGFloat(12 + 8 * random(9))
        let rect = CGRect(x: -w / 2, y: -h / 2, width: w, height: h)
        switch index % 3 {
        case 0: piece.fill(SwiftUI.Path(rect), with: .color(color))
        case 1: piece.fill(SwiftUI.Path(ellipseIn: CGRect(x: -w / 2, y: -w / 2, width: w, height: w)), with: .color(color))
        default: piece.fill(SparkleShape().path(in: CGRect(x: -h / 2, y: -h / 2, width: h, height: h)), with: .color(color))
        }
    }

}

/// Board 181: day 1 comes back beside today. No price here.
private struct LookBackPage: View {
    let model: AppModel
    let look: LookBack
    let path: Path
    let moment: ShareMoment
    let onPlans: (() -> Void)?
    let onClose: () -> Void
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    var body: some View {
        VStack(spacing: 0) {
            ShowFriendButton(moment: moment, path: path)
            ScrollView {
                VStack(spacing: Space.peer) {
                    VStack(spacing: Space.close) {
                        TouchPip(size: PipSize.hero, mood: .celebrating, moment: .proud)
                        Text("Look how far you've come").typography(.display).accessibilityAddTraits(.isHeader)
                        Text(look.calmer == nil ? "Camp 1. Seven brave steps." : "Camp 1. This is how nervous you were.")
                            .typography(.body).foregroundStyle(Palette.inkSecondary)
                    }
                    .multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
                    VStack(spacing: Space.beside) {
                        card("Day 1", look.first, felt: look.calmer?.first)
                        card("Today", look.latest, felt: look.calmer?.latest)
                    }
                }
                .frame(maxWidth: .infinity)
                .padding(.horizontal, Inset.page)
                .padding(.vertical, Space.beside)
            }
            .scrollBounceBehavior(.basedOnSize)
            VStack(spacing: Space.close) {
                if let onPlans {
                    PrimaryButton(title: String(localized: "See what's next"), path: path, action: onPlans)
                    QuietButton(title: "Back to my climb", action: onClose)
                } else {
                    PrimaryButton(title: String(localized: "Back to my climb"), path: path, action: onClose)
                }
            }
            .padding(.horizontal, Inset.page)
            .padding(.bottom, Space.tight)
        }
        .background {
            LinearGradient(colors: [Palette.skyTop, Palette.goldTint], startPoint: .top, endPoint: .bottom).ignoresSafeArea()
        }
    }

    private func card(_ day: LocalizedStringKey, _ step: Completion, felt: Nerves?) -> some View {
        VStack(alignment: .leading, spacing: Space.close) {
            Text(day).typography(.caption).textCase(.uppercase).tracking(0.5).foregroundStyle(Palette.goldText)
            Text(model.curriculum?.exercise(path: path, id: step.challengeID)?.title ?? "").typography(.cardTitle)
            if let felt {
                let layout = dynamicTypeSize.isAccessibilitySize
                    ? AnyLayout(VStackLayout(alignment: .leading, spacing: Space.close)) : AnyLayout(HStackLayout(spacing: Space.beside))
                layout {
                    Text(felt.long).typography(.label).foregroundStyle(Palette.inkSecondary)
                    if !dynamicTypeSize.isAccessibilitySize { Spacer(minLength: 0) }
                    HStack(spacing: Space.close) {
                        ForEach(Nerves.allCases, id: \.self) { value in
                            Capsule().fill(value <= felt ? Palette.gold : Palette.hairline).frame(width: 32, height: 8)
                        }
                    }
                    .accessibilityHidden(true)
                }
            }
        }
        .fixedSize(horizontal: false, vertical: true)
        .padding(Inset.card)
        .frame(maxWidth: .infinity, alignment: .leading)
        .cardSurface()
        .accessibilityElement(children: .combine)
    }
}
