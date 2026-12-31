import SwiftUI

/// Getting ready for something real, a little every day (DESIGN.md 40): 7 or 14 practice days, or an
/// event's steps once more. They take no place on the climb: no sparks, no camp, one small step a day.

extension ComingUp {
    init?(_ situation: PracticeSituation) {
        guard let found = Self.allCases.first(where: { $0.situation == situation }) else { return nil }
        self = found
    }
}

/// What the event's row opens over the page: getting ready for something new, more ways to get
/// ready for what the climb is already for, or today's practice.
enum EventCover: Identifiable {
    case add
    case practise(EventPlan)
    case steps(RepeatPlan)
    var id: String {
        switch self {
        case .add: "add"
        case .practise: "practise"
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
                    case .practise(let event):
                        AddEventView(model: model, profile: profile, onClimbAlready: event) { _ in cover = nil }
                    case .steps(let plan):
                        RepeatStepView(model: model, profile: profile, plan: profile.repeatPlans.first { $0.id == plan.id } ?? plan)
                    }
                }
                // The page's own margins would otherwise reach the pages it opens.
                .contentMargins(.all, 0, for: .scrollContent)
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
    /// One sheet, never two on the page: iOS can drop one of them, and the button then does nothing.
    private enum Sheet: Identifiable {
        case stop, plans, welcome(last: Bool)
        var id: String {
            switch self {
            case .stop: "stop"
            case .plans: "plans"
            case .welcome: "welcome"
            }
        }
    }
    @State private var sheet: Sheet?
    @State private var plansOpen = false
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
                    QuietButton(title: "Stop these steps") { sheet = .stop }
                }
            }
        }
        .animation(Motion.change(reduceMotion), value: isDone)
        .foregroundStyle(Palette.ink)
        .background(Palette.ground.ignoresSafeArea())
        .haptic(.finish, trigger: finished)
        .sheet(item: $sheet, onDismiss: plansClosed) { sheet in
            switch sheet {
            case .stop: TrayContainer { stopTray }
            case .plans: ProView(model: model, profile: profile, backTitle: "Back to my steps", reason: plansReason)
            case .welcome(let last): WelcomeOfferSheet(model: model, profile: profile, backTitle: "Back to my steps", isLast: last)
            }
        }
    }

    private var plansReason: PlansReason {
        plan.programLength.map { .preparation(plan.situation, length: $0, remaining: plan.stepsLeft) }
            ?? .event(plan.situation, days: plan.eventDay.map { $0 - today }, steps: plan.stepsLeft)
    }

    /// The welcome price follows the plans when it's due, as everywhere else.
    private func plansClosed() {
        guard plansOpen else { return }
        plansOpen = false
        if let last = model.plansClosed() { sheet = .welcome(last: last) }
    }

    private var stopTray: some View {
        VStack(alignment: .leading, spacing: Space.beside) {
            Text("Stop these steps?").typography(.title).accessibilityAddTraits(.isHeader)
            Text("The ones you've done stay in Growth. You can plan them again whenever you like.")
                .typography(.body).foregroundStyle(Palette.inkSecondary)
                .fixedSize(horizontal: false, vertical: true)
            Button("Keep them") { sheet = nil }.buttonStyle(PrimaryFillStyle(path: path))
            QuietButton(title: "Stop them") {
                Task {
                    guard await model.stopRepeat(plan) else { return }
                    sheet = nil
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
            TaskLink(title: "Stop these steps", path: path) { sheet = .stop }.disabled(saving)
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
            if plan.stepsLeft > 0 { QuietButton(title: "Stop these steps") { sheet = .stop } }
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
            PrimaryButton(title: String(localized: "See plans"), path: path) { plansOpen = true; sheet = .plans }
            QuietButton(title: "Stop these steps") { sheet = .stop }
        }
    }
}
