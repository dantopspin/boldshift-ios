import SwiftUI

/// Doing an event's steps again, for the next interview or after the summit (DESIGN.md 34).
/// They take no place on the climb: no sparks, no camp, one small step a day.

extension ComingUp {
    init?(_ situation: PracticeSituation) {
        guard let found = Self.allCases.first(where: { $0.situation == situation }) else { return nil }
        self = found
    }
}

/// What the event's row opens over the page: planning one, or its steps the next time around.
enum EventCover: Identifiable {
    case add
    case steps(RepeatPlan)
    var id: String {
        switch self {
        case .add: "add"
        case .steps(let plan): plan.id.uuidString
        }
    }
    init(again plan: RepeatPlan?) { self = plan.map(Self.steps) ?? .add }
}

extension View {
    /// Goes on the page, not on the row: the row is one VoiceOver element, and what opens from inside
    /// one can't be reached. `onClimb` runs once the page has closed, with the path the steps are on.
    func eventCover(_ cover: Binding<EventCover?>, model: AppModel, onClimb: @escaping (Path) -> Void) -> some View {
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
    @State private var finished = 0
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
                    reason: .event(plan.situation, days: plan.eventDay.map { $0 - today }, steps: plan.stepsLeft), backTitle: "Back to my steps")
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
        Task {
            let done = await model.finishRepeatStep(plan, step: step.id)
            saving = false
            if done { finished += 1 } else { dismiss() }
        }
    }

    private func words(_ step: Challenge) -> some View {
        VStack(alignment: .leading, spacing: Space.peer) {
            VStack(alignment: .leading, spacing: Space.close) {
                Text("Step \(plan.doneDays.count + 1) of \(plan.stepIDs.count) · \(event)")
                    .typography(.caption).textCase(.uppercase).tracking(0.5).foregroundStyle(Palette.goldText)
                Text(step.title).typography(.display).accessibilityAddTraits(.isHeader).accessibilityIdentifier("repeat.title")
                Text(step.text(for: .standard) ?? step.description).typography(.body).foregroundStyle(Palette.inkSecondary)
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
                Text(plan.stepsLeft == 0 ? "You've been through every step again. That's what practice looks like."
                     : "That's \(plan.doneDays.count) of \(plan.stepIDs.count). The next one is ready tomorrow.")
                    .typography(.body).foregroundStyle(Palette.inkSecondary)
            })
        } answers: {
            PrimaryButton(title: String(localized: "Done"), path: path) { dismiss() }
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
