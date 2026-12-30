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
    case preparation
    case steps(RepeatPlan)
    var id: String {
        switch self {
        case .add: "add"
        case .preparation: "preparation"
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
                    case .preparation:
                        PreparationProgramView(model: model, profile: profile) { cover = nil }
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
                if plan.programLength != nil {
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
                }
                Text(step.text(for: plan.programLength == nil ? .standard : version) ?? step.description)
                    .typography(.body).foregroundStyle(Palette.inkSecondary)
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
                Text(plan.stepsLeft == 0 ? (plan.programLength != nil ? "Program complete" : "You're ready.") : "Done for today").typography(.display).accessibilityAddTraits(.isHeader)
                Text(plan.stepsLeft == 0 ? (plan.programLength != nil ? "You completed each practice. Your climb and sparks stay as they are." : "You've been through every step again. That's what practice looks like.")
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


/// Preview and start a repeatable program; the existing RepeatPlan writer owns every saved step.
private struct PreparationProgramView: View {
    let model: AppModel
    let profile: Profile
    let onStarted: () -> Void
    private enum Page { case situation, length, focus, review }
    @State private var page = Page.situation
    @State private var choice: ComingUp?
    @State private var length: PreparationLength?
    @State private var worry: EventWorry?
    @State private var expanded = false
    @State private var showingPro = false
    @State private var saving = false
    @Environment(\.dismiss) private var dismiss
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private var path: Path { choice?.path ?? profile.selectedPath }
    private var situation: PracticeSituation { choice?.situation ?? .presentation }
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
                        reason: .event(situation, days: nil, steps: length?.rawValue ?? 0),
                        backTitle: "Back to my program")
    }

    private func move(to next: Page) {
        withAnimation(Motion.change(reduceMotion)) { page = next }
    }

    @ViewBuilder private var screen: some View {
        switch page {
        case .situation:
            AskPage(done: 0, total: 4, path: path, onBack: { dismiss() }) {
                AnyView(Text("What are you preparing for?").typography(.display).accessibilityAddTraits(.isHeader))
            } answers: {
                AnswerList(options: ComingUp.allCases.map { ($0, $0.title) }, selected: choice, path: path) {
                    choice = $0
                    worry = nil
                    move(to: .length)
                }
                QuietButton(title: "Not now") { dismiss() }
            }
        case .length:
            AskPage(done: 1, total: 4, path: path, onBack: { move(to: .situation) }) {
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
            AskPage(done: 2, total: 4, path: path, onBack: { move(to: .length) }) {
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
                AskPage(done: 3, total: 4, path: path, onBack: { move(to: .focus) }) {
                    AnyView(VStack(spacing: Space.close) {
                        Text("This program is unavailable").typography(.display).accessibilityAddTraits(.isHeader)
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
        AskPage(done: 3, total: 4, path: path, onBack: { move(to: .focus) }, mood: nil) {
            AnyView(VStack(spacing: Space.close) {
                Text("\(steps.count) practice days").typography(.display).accessibilityAddTraits(.isHeader)
                Text(situation.title).typography(.cardTitle)
                Text("At your pace. Private practice is the default; your climb and sparks stay as they are.")
                    .typography(.body).foregroundStyle(Palette.inkSecondary)
            })
        } answers: {
            VStack(alignment: .leading, spacing: Space.beside) {
                Eyebrow("Your program")
                ForEach(steps.prefix(3), id: \.id) { step in previewRow(step) }
                if steps.count > 3 {
                    DisclosureGroup(isExpanded: $expanded) {
                        VStack(alignment: .leading, spacing: Space.beside) {
                            ForEach(steps.dropFirst(3), id: \.id) { step in previewRow(step) }
                        }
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
                PrimaryButton(title: String(localized: "Start program"), path: path) {
                    guard !saving, let length else { return }
                    saving = true
                    Task {
                        let started = await model.startPreparation(situation: situation, worry: worry, length: length)
                        saving = false
                        if started { onStarted() }
                    }
                }
            } else {
                Text("Programs come with Pro. Private rehearsals in Practice stay free.")
                    .typography(.caption).foregroundStyle(Palette.inkSecondary)
                PrimaryButton(title: String(localized: "See plans"), path: path) { showingPro = true }
            }
            QuietButton(title: "Not now") { dismiss() }
        }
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
