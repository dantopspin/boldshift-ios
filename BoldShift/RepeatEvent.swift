import SwiftUI

/// Getting ready for something real, a little every day (DESIGN.md 40): 7 or 14 practice days, or an
/// event's steps once more. They take no place on the climb: no sparks, no camp, one small step a day.

extension ComingUp {
    init?(_ situation: PracticeSituation) {
        guard let found = Self.allCases.first(where: { $0.situation == situation }) else { return nil }
        self = found
    }
}

/// What the event's row opens over the page: planning one, getting ready off the climb, or today's practice.
enum EventCover: Identifiable {
    case add
    case getReady
    case steps(RepeatPlan)
    var id: String {
        switch self {
        case .add: "add"
        case .getReady: "getReady"
        case .steps(let plan): plan.id.uuidString
        }
    }
}

extension View {
    /// Goes on the page, not on the row: the row is one VoiceOver element, and what opens from inside
    /// one can't be reached. `onClimb` runs once the page has closed, with the path the steps are on.
    func eventCover(_ cover: Binding<EventCover?>, model: AppModel, onClimb: @escaping (Path) -> Void = { _ in }) -> some View {
        modifier(EventCovers(cover: cover, model: model, onClimb: onClimb))
    }
}

private struct EventCovers: ViewModifier {
    @Binding var cover: EventCover?
    let model: AppModel
    let onClimb: (Path) -> Void
    @State private var climbs: Path?

    func body(content: Content) -> some View {
        content.fullScreenCover(item: $cover, onDismiss: {
            guard let path = climbs else { return }
            climbs = nil
            onClimb(path)
        }) { current in
            if case .ready(let profile) = model.launch {
                Group {
                    switch current {
                    case .add:
                        AddEventView(model: model, profile: profile) { climb in
                            climbs = climb
                            cover = nil
                        }
                    case .getReady:
                        GetReadyView(model: model, profile: profile) { cover = nil }
                    case .steps(let plan):
                        RepeatStepView(model: model, profile: profile, plan: profile.repeatPlans.first { $0.id == plan.id } ?? plan)
                    }
                }
                .holdClimbRoute(model)
            }
        }
    }
}

/// Today's step of the plan, or a kind word when it's done.
private struct RepeatStepView: View {
    let model: AppModel
    let profile: Profile
    let plan: RepeatPlan
    @State private var asksToStop = false
    @State private var showingPro = false
    @State private var saving = false
    @State private var saveFailed = false
    /// The slide latches after a commit. A failed write gets a fresh control,
    /// not a dismissed page or a permanently disabled slide.
    @State private var retry = 0
    @State private var finished = 0
    @State private var version: Variant = .alternative
    @Environment(\.dismiss) private var dismiss
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private var today: Int { model.day(for: profile) ?? 0 }
    private var path: Path { ComingUp(plan.situation)?.path ?? profile.selectedPath }
    private var isDone: Bool { plan.stepsLeft == 0 || plan.doneToday(today) }
    private var isLocked: Bool { model.purchases.checked && !model.purchases.hasPro }
    private var event: Text { Text(EventPhase.unscheduled.heading(for: plan.situation).title) }

    var body: some View {
        ZStack {
            if isDone {
                donePage.transition(.opacity)
            } else if isLocked {
                lockedPage.transition(.opacity)
            } else if let step = model.curriculum?.nextStep(of: plan) {
                TaskPage(scene: step.scene ?? .speak, step: step.day, path: path, saving: saving, slide: "Slide when it's done", start: "I did it",
                         onStart: { finish(step) }, onClose: { dismiss() }) { words(step) }
                    .id(retry)
                    .transition(.opacity)
            } else {
                AskPage(done: plan.doneDays.count, total: plan.stepIDs.count, path: path,
                        onBack: { dismiss() }, mood: .resting) {
                    AnyView(VStack(spacing: Space.close) {
                        Text("This step isn't available").typography(.display).accessibilityAddTraits(.isHeader)
                        Text("Your completed steps are kept. You can return to Practice.")
                            .typography(.body).foregroundStyle(Palette.inkSecondary)
                    })
                } answers: {
                    PrimaryButton(title: String(localized: "Back to Practice"), path: path) { dismiss() }
                    QuietButton(title: "Stop these steps") { asksToStop = true }
                }
            }
        }
        .animation(Motion.change(reduceMotion), value: isDone)
        .foregroundStyle(Palette.ink)
        .background(Palette.ground.ignoresSafeArea())
        .haptic(.finish, trigger: finished)
        .traySheet(isPresented: $asksToStop) { stopTray }
        .plansSheet(isPresented: $showingPro, model: model, profile: profile,
                    reason: plan.programLength.map { .preparation(plan.situation, length: $0, remaining: plan.stepsLeft) }
                        ?? .event(plan.situation, days: plan.eventDay.map { $0 - today }, steps: plan.stepsLeft), backTitle: "Back to my steps")
    }

    private var stopTray: some View {
        VStack(alignment: .leading, spacing: Space.beside) {
            Text("Stop these steps?").typography(.title).accessibilityAddTraits(.isHeader)
            Text("The ones you've done stay in Growth. You can plan them again whenever you like.")
                .typography(.body).foregroundStyle(Palette.inkSecondary)
                .fixedSize(horizontal: false, vertical: true)
            Button("Keep them") { asksToStop = false }.buttonStyle(PrimaryFillStyle(path: path))
            QuietButton(title: "Stop them") {
                Task {
                    guard await model.stopRepeat(plan) else { return }
                    asksToStop = false
                    dismiss()
                }
            }
        }
        .disabled(model.busy)
    }

    private func finish(_ step: Challenge) {
        guard !saving else { return }
        saving = true
        saveFailed = false
        Task {
            let done = await model.finishRepeatStep(plan, step: step.id)
            saving = false
            if done {
                finished += 1
            } else {
                saveFailed = true
                retry += 1
                // The selected version and the current practice stay on screen.
                // A later tap is checked against the same saved step ID.
            }
        }
    }

    private func words(_ step: Challenge) -> some View {
        VStack(alignment: .leading, spacing: Space.peer) {
            VStack(alignment: .leading, spacing: Space.close) {
                Text("Day \(plan.doneDays.count + 1) of \(plan.stepIDs.count) · \(event)")
                    .typography(.caption).textCase(.uppercase).tracking(0.5).foregroundStyle(Palette.goldText)
                Text(step.title).typography(.display).accessibilityAddTraits(.isHeader).accessibilityIdentifier("repeat.title")
                if saveFailed {
                    Text("This practice wasn't saved. Your previous practices are safe. Try again.")
                        .typography(.body).foregroundStyle(Palette.inkSecondary)
                        .accessibilityIdentifier("repeat.saveFailed")
                }
                Menu {
                    ForEach([Variant.alternative, .gentle, .standard], id: \.self) { option in
                        if step.supports(option) {
                            Button(option.title) { version = option }
                        }
                    }
                } label: {
                    Label(version.title, systemImage: "chevron.down")
                        .typography(.label).foregroundStyle(Palette.accent(for: path))
                        .frame(minHeight: Metrics.minTapTarget)
                }
                .accessibilityLabel("Practice version")
                .accessibilityValue(version.title)
                .accessibilityIdentifier("preparation.version")
                .disabled(saving)
                Text(step.text(for: version) ?? step.description)
                    .typography(.body).foregroundStyle(Palette.inkSecondary)
                    .accessibilityIdentifier("repeat.instruction")
            }
            .fixedSize(horizontal: false, vertical: true)
            if let say = step.say { SayCard(text: say) }
            TaskLink(title: "Stop these steps", path: path) { asksToStop = true }.disabled(saving)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private var donePage: some View {
        AskPage(done: plan.doneDays.count, total: plan.stepIDs.count, path: path, mood: plan.stepsLeft == 0 ? .celebrating : .happy, pipSize: PipSize.hero) {
            AnyView(VStack(spacing: Space.close) {
                Text(plan.stepsLeft == 0 ? "You're ready." : "Done for today").typography(.display).accessibilityAddTraits(.isHeader)
                Text(plan.stepsLeft == 0 ? "You've done all \(plan.stepIDs.count) practices. Your climb and sparks stay as they are."
                     : "That's \(plan.doneDays.count) of \(plan.stepIDs.count). The next one is ready tomorrow.")
                    .typography(.body).foregroundStyle(Palette.inkSecondary)
            })
        } answers: {
            PrimaryButton(title: String(localized: "Done"), path: path) { dismiss() }
            if plan.stepsLeft > 0 { QuietButton(title: "Stop these steps") { asksToStop = true } }
        }
    }

    /// Pro has ended. What was done stays, and stopping is always possible.
    private var lockedPage: some View {
        AskPage(done: plan.doneDays.count, total: plan.stepIDs.count, path: path, onBack: { dismiss() }, mood: .resting) {
            AnyView(VStack(spacing: Space.close) {
                Text("These steps come with Pro").typography(.display).accessibilityAddTraits(.isHeader)
                Text("The ones you've done are kept. Private rehearsals in Practice stay free.")
                    .typography(.body).foregroundStyle(Palette.inkSecondary)
            })
        } answers: {
            PrimaryButton(title: String(localized: "See plans"), path: path) { showingPro = true }
            QuietButton(title: "Stop these steps") { asksToStop = true }
        }
    }
}


/// What's coming up, then one question: a rehearsal now, or a little every day (boards 201 and 40).
/// Nothing is saved before "Start day 1"; the existing RepeatPlan writer owns every saved step.
private struct GetReadyView: View {
    let model: AppModel
    let profile: Profile
    let onStarted: () -> Void
    private enum Page { case situation, how, rehearsal, length, focus, review }
    @State private var page = Page.situation
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @State private var choice: PracticeSituation?
    @State private var scenario: PrepareScenario?
    @State private var length: PreparationLength?
    @State private var worry: EventWorry?
    @State private var expanded = false
    @State private var showingPro = false
    @State private var saving = false
    @Environment(\.dismiss) private var dismiss
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private var path: Path { choice.flatMap { ComingUp($0)?.path } ?? profile.selectedPath }
    private var situation: PracticeSituation { choice ?? .presentation }
    /// The five events, and a call, which has rehearsals but no steps of its own.
    private static let options = ComingUp.allCases.map { ($0.situation, $0.title) } + [(PracticeSituation.call, String(localized: "A phone call"))]
    private var preview: RepeatPlan? {
        guard choice != nil, let length, let day = model.day(for: profile) else { return nil }
        return model.curriculum?.preparationPlan(for: profile, situation: situation, worry: worry,
                                                length: length, today: day)
    }
    private var previewProfile: Profile {
        var copy = profile
        copy.selectedPath = path
        return copy
    }

    var body: some View {
        ZStack { screen.id(page).transition(.opacity) }
            .foregroundStyle(Palette.ink)
            .background(Palette.ground.ignoresSafeArea())
            .disabled(model.busy || saving)
            .plansSheet(isPresented: $showingPro, model: model, profile: previewProfile,
                        reason: length.map { .preparation(situation, length: $0, remaining: $0.rawValue) } ?? .browse,
                        backTitle: "Back to my plan")
    }

    private func move(to next: Page) {
        withAnimation(Motion.change(reduceMotion)) { page = next }
    }

    @ViewBuilder private var screen: some View {
        switch page {
        case .situation:
            AskPage(done: 0, total: 4, path: path, onBack: { dismiss() }) {
                AnyView(Text("What's coming up?").typography(.display).accessibilityAddTraits(.isHeader))
            } answers: {
                AnswerList(options: Self.options, selected: choice, path: path) {
                    choice = $0
                    worry = nil
                    move(to: ComingUp($0) == nil ? .rehearsal : .how)
                }
                QuietButton(title: "Not now") { dismiss() }
            }
        case .how:
            AskPage(done: 1, total: 4, path: path, onBack: { move(to: .situation) }, mood: .determined) {
                AnyView(VStack(spacing: Space.close) {
                    Text("How do you want to get ready?").typography(.display).accessibilityAddTraits(.isHeader)
                    Text(ComingUp(situation)?.title ?? situation.title).typography(.body).foregroundStyle(Palette.inkSecondary)
                })
            } answers: {
                way(.practice, "One rehearsal now", detail: "A few minutes with Pip", tag: "Free", id: "ready.once") { move(to: .rehearsal) }
                way(.clock, "A little every day", detail: "7 or 14 days, one small step each", tag: "Pro", id: "ready.daily") { move(to: .length) }
                QuietButton(title: "Not now") { dismiss() }
            }
        case .rehearsal:
            AskPage(done: 3, total: 4, path: path, onBack: { move(to: ComingUp(situation) == nil ? .situation : .how) }) {
                AnyView(Text("Which one is closest?").typography(.display).accessibilityAddTraits(.isHeader))
            } answers: {
                let scenarios = (try? PrepareLibrary.scenarios(for: situation)) ?? []
                AnswerList(options: scenarios.map { ($0.id, $0.title) }, path: path) { id in
                    scenario = scenarios.first { $0.id == id }
                }
                QuietButton(title: "Not now") { dismiss() }
            }
            .fullScreenCover(item: $scenario, onDismiss: { dismiss() }) { item in
                NavigationStack { RehearsalView(situation: item.situation, path: path, script: item.script) }
            }
        case .length:
            AskPage(done: 2, total: 4, path: path, onBack: { move(to: .how) }) {
                AnyView(VStack(spacing: Space.close) {
                    Text("How much practice?").typography(.display).accessibilityAddTraits(.isHeader)
                    Text("One practice per day, whenever you have time. Breaks don't reset the plan.")
                        .typography(.body).foregroundStyle(Palette.inkSecondary)
                })
            } answers: {
                AnswerList(options: PreparationLength.allCases.map { ($0, String(localized: "\($0.rawValue) practice days")) },
                           selected: length, path: path) {
                    length = $0
                    move(to: .focus)
                }
            }
        case .focus:
            AskPage(done: 3, total: 4, path: path, onBack: { move(to: .length) }) {
                AnyView(Text("What would you like to practise more?").typography(.display).accessibilityAddTraits(.isHeader))
            } answers: {
                AnswerList(options: EventWorry.allCases.map { ($0, $0.title(for: situation)) }, selected: worry, path: path) {
                    worry = $0
                    expanded = false
                    move(to: .review)
                }
                QuietButton(title: "A bit of everything") { worry = nil; expanded = false; move(to: .review) }
            }
        case .review:
            if let plan = preview, let steps = model.curriculum?.preparationSteps(of: plan), steps.count == plan.stepIDs.count {
                review(steps: steps)
            } else {
                AskPage(done: 4, total: 4, path: path, onBack: { move(to: .focus) }) {
                    AnyView(VStack(spacing: Space.close) {
                        Text("This plan is unavailable").typography(.display).accessibilityAddTraits(.isHeader)
                        Text("Your existing practice stays saved. You can return to Practice.")
                            .typography(.body).foregroundStyle(Palette.inkSecondary)
                    })
                } answers: {
                    PrimaryButton(title: String(localized: "Back to Practice"), path: path) { dismiss() }
                }
            }
        }
    }

    private func review(steps: [Challenge]) -> some View {
        AskPage(done: 4, total: 4, path: path, onBack: { move(to: .focus) }, mood: nil) {
            AnyView(VStack(spacing: Space.close) {
                Text("\(steps.count) practice days").typography(.display).accessibilityAddTraits(.isHeader)
                Text(situation.title).typography(.cardTitle)
                Text("At your pace. Private practice is the default; your climb and sparks stay as they are.")
                    .typography(.body).foregroundStyle(Palette.inkSecondary)
            })
        } answers: {
            VStack(alignment: .leading, spacing: Space.beside) {
                Eyebrow("Your plan")
                ForEach(steps.prefix(3), id: \.id) { step in previewRow(step) }
                if steps.count > 3 {
                    DisclosureGroup(isExpanded: $expanded) {
                        VStack(alignment: .leading, spacing: Space.beside) {
                            ForEach(steps.dropFirst(3), id: \.id) { step in previewRow(step) }
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(.top, Space.close)
                    } label: { Text("See all \(steps.count) practices").typography(.label) }
                    .frame(minHeight: Metrics.minTapTarget)
                }
            }
            .padding(Inset.card)
            .frame(maxWidth: .infinity, alignment: .leading)
            .cardSurface()
            if !model.purchases.checked {
                ProgressView()
            } else if model.purchases.hasPro {
                PrimaryButton(title: String(localized: "Start day 1"), path: path) {
                    guard !saving, let length else { return }
                    saving = true
                    Task {
                        let started = await model.startPreparation(situation: situation, worry: worry, length: length)
                        saving = false
                        if started { onStarted() }
                    }
                }
            } else {
                Text("A little every day comes with Pro. Private rehearsals stay free.")
                    .typography(.caption).foregroundStyle(Palette.inkSecondary)
                PrimaryButton(title: String(localized: "See plans"), path: path) { showingPro = true }
            }
            QuietButton(title: "Not now") { dismiss() }
        }
    }

    private func way(_ icon: BrandIcon.Kind, _ title: LocalizedStringKey, detail: LocalizedStringKey, tag: LocalizedStringKey,
                     id: String, action: @escaping () -> Void) -> some View {
        let large = dynamicTypeSize.isAccessibilitySize
        let layout = large ? AnyLayout(VStackLayout(alignment: .leading, spacing: Space.close)) : AnyLayout(HStackLayout(spacing: Space.beside))
        return Button(action: action) {
            layout {
                IconTile(kind: icon, path: path)
                VStack(alignment: .leading, spacing: Space.tight) {
                    Text(title).typography(.cardTitle)
                    Text(detail).typography(.caption).foregroundStyle(Palette.inkSecondary)
                }
                .multilineTextAlignment(.leading)
                .fixedSize(horizontal: false, vertical: true)
                if !large { Spacer(minLength: 0) }
                // Once they have Pro, both are simply theirs.
                if model.purchases.checked, !model.purchases.hasPro {
                    Text(tag).typography(.caption).foregroundStyle(Palette.goldText)
                }
            }
            .padding(Inset.card)
            .frame(maxWidth: .infinity, alignment: .leading)
            .contentShape(Rectangle())
            .cardSurface()
        }
        .buttonStyle(PressableButtonStyle())
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier(id)
    }

    private func previewRow(_ step: Challenge) -> some View {
        VStack(alignment: .leading, spacing: Space.tight) {
            Text("Day \(step.day)").typography(.caption).foregroundStyle(Palette.inkSecondary)
            Text(step.title).typography(.label)
        }
        .fixedSize(horizontal: false, vertical: true)
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("program.preview.\(step.day)")
    }
}
