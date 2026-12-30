import SwiftUI

/// Getting ready for something real, from You or Practice (DESIGN.md 29 and 40): what, when, then
/// how: climb up to it, one rehearsal now, or a little every day. Nothing is saved or switched
/// before the last button.
struct AddEventView: View {
    let model: AppModel
    let profile: Profile
    /// What the climb is for already: only the other ways to get ready are left to ask about.
    var onClimbAlready: EventPlan?
    /// It's saved. A path when they chose to climb now; nil for a countdown or daily practice.
    let onAdded: (_ climb: Path?) -> Void
    private enum Page { case situation, when, how, worry, plan, rehearsal, length, review }
    private enum Way { case climb, daily }
    @State private var page: Page?
    @State private var choice: PracticeSituation?
    @State private var eventDay: Int?
    @State private var way = Way.climb
    @State private var worry: EventWorry?
    @State private var length: PreparationLength?
    @State private var scenario: PrepareScenario?
    @State private var expanded = false
    @State private var saving = false
    /// The plans page speaks of the daily practice, not of the climb.
    @State private var buysDaily = false
    @State private var showingPro = false
    @Environment(\.dismiss) private var dismiss
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    /// The five events, and a call, which has rehearsals but no steps of its own.
    private static let options = ComingUp.allCases.map { ($0.situation, $0.title) } + [(PracticeSituation.call, String(localized: "A phone call"))]
    private var situation: PracticeSituation { choice ?? onClimbAlready?.situation ?? .presentation }
    private var path: Path { ComingUp(situation)?.path ?? profile.selectedPath }
    private var today: Int { model.day(for: profile) ?? 0 }
    private let total = 5
    /// The plans page draws the climb these steps are on, not the one they came from. Never saved.
    private var previewProfile: Profile {
        var copy = profile
        copy.selectedPath = path
        return copy
    }
    /// Past midnight on these pages, a day that has gone by counts as "not sure".
    private var day: Int? { (eventDay ?? onClimbAlready?.eventDay).flatMap { $0 >= today ? $0 : nil } }
    private var plan: EventPlan? {
        guard let choice, ComingUp(choice) != nil else { return nil }
        return model.curriculum?.addedEvent(for: profile, situation: situation, worry: worry, eventDay: day, today: today)
    }
    /// They've done this climb's steps: the same ones, once more.
    private var again: RepeatPlan? {
        guard let choice, ComingUp(choice) != nil else { return nil }
        return model.curriculum?.repeatPlan(for: profile, situation: situation, worry: worry, eventDay: day, today: today)
    }
    /// The lengths that fit before the day; none while another daily plan is open.
    private var lengths: [PreparationLength] {
        PreparationLength.allCases.filter { length in
            (day.map { $0 - today >= length.rawValue } ?? true)
                && model.curriculum?.preparationPlan(for: profile, situation: situation, worry: nil, length: length, today: today) != nil
        }
    }
    private var preview: RepeatPlan? {
        guard let length else { return nil }
        return model.curriculum?.preparationPlan(for: profile, situation: situation, worry: worry, length: length, today: today)
    }
    private var count: Int { again?.stepIDs.count ?? plan.map(profile.stepsLeft(in:)) ?? 0 }

    var body: some View {
        ZStack { screen(page ?? first).id(page ?? first).transition(.opacity) }
            .foregroundStyle(Palette.ink)
            .background(Palette.ground.ignoresSafeArea())
            .disabled(model.busy || saving)
            .plansSheet(isPresented: $showingPro, model: model, profile: previewProfile,
                        reason: buysDaily ? length.map { .preparation(situation, length: $0, remaining: $0.rawValue) } ?? .browse
                            : .event(situation, days: day.map { $0 - today }, steps: count),
                        backTitle: "Back to my plan")
    }

    private func move(to next: Page) { withAnimation(Motion.change(reduceMotion)) { page = next } }

    /// One way left is no question: too close to the day for daily practice, it's the rehearsal.
    private var first: Page { onClimbAlready == nil ? .situation : lengths.isEmpty ? .rehearsal : .how }

    @ViewBuilder private func screen(_ page: Page) -> some View {
        switch page {
        case .situation:
            AskPage(done: 0, total: total, path: profile.selectedPath, onBack: { dismiss() }, mood: .hiding, pipSize: PipSize.medium, closer: true,
                    // A call has no steps to fit before a day.
                    next: .init(ready: choice != nil) { move(to: choice.flatMap(ComingUp.init) == nil ? .rehearsal : .when) }) {
                AnyView(Text("What's coming up?").typography(.display).accessibilityAddTraits(.isHeader))
            } answers: {
                AnswerList(options: Self.options, selected: choice, path: profile.selectedPath, moves: false) {
                    guard choice != $0 else { return }
                    choice = $0
                    eventDay = nil
                    worry = nil
                }
                QuietButton(title: "Not now") { dismiss() }
            }
        case .when:
            AskPage(done: 1, total: total, path: path, onBack: { move(to: .situation) }, next: .init(ready: eventDay != nil) { move(to: .how) }) {
                AnyView(Text("When is it?").typography(.display).accessibilityAddTraits(.isHeader))
            } answers: {
                EventCalendar(today: today, timezoneID: profile.timezoneID, selected: eventDay, path: path) { eventDay = $0 }
                QuietButton(title: "Later, or not sure") { eventDay = nil; move(to: .how) }
            }
        case .how:
            AskPage(done: 2, total: total, path: path, onBack: { if onClimbAlready == nil { move(to: .when) } else { dismiss() } }, mood: .determined) {
                AnyView(VStack(spacing: Space.close) {
                    Text("How do you want to get ready?").typography(.display).accessibilityAddTraits(.isHeader)
                    Text([ComingUp(situation)?.title ?? situation.title, day.map { EventPhase.daysToGo($0 - today) }].compactMap(\.self).joined(separator: " · "))
                        .typography(.body).foregroundStyle(Palette.inkSecondary)
                })
            } answers: {
                if plan != nil || again != nil {
                    wayButton(.climb, count == 0 ? "Count down the days" : "Climb up to it",
                              detail: count == 0 ? "Your opening line on the day" : again != nil ? "The steps you know, once more" : "Small steps on \(path.title), one a day",
                              tag: climbTag, id: "ready.climb") { way = .climb; move(to: .worry) }
                }
                wayButton(.practice, "One rehearsal now", detail: "A few minutes with Pip", tag: "Free", id: "ready.once") { move(to: .rehearsal) }
                if !lengths.isEmpty {
                    wayButton(.clock, "A little every day", detail: "Private practice, beside your climb", tag: "Pro", id: "ready.daily") { way = .daily; move(to: .length) }
                }
                QuietButton(title: "Not now") { dismiss() }
            }
        case .worry:
            AskPage(done: way == .daily ? 4 : 3, total: total, path: path, onBack: { move(to: way == .daily ? .length : .how) }, mood: .nervous,
                    next: .init(ready: worry != nil) { move(to: way == .daily ? .review : .plan) }) {
                AnyView(Text("What worries you most?").typography(.display).accessibilityAddTraits(.isHeader))
            } answers: {
                AnswerList(options: EventWorry.allCases.map { ($0, $0.title(for: situation)) }, selected: worry, path: path, moves: false) {
                    worry = $0
                    expanded = false
                }
                QuietButton(title: "Skip") { worry = nil; expanded = false; move(to: way == .daily ? .review : .plan) }
            }
        case .plan:
            if plan != nil || again != nil {
                AddedPlanPage(profile: profile, situation: situation, path: path, eventDay: day, days: day.map { $0 - today },
                              count: count, firstStep: plan?.firstStep ?? 1, isAgain: again != nil, canCount: plan != nil,
                              access: access, onBack: { move(to: .worry) }, onPlans: { buysDaily = false; showingPro = true },
                              onAdd: { save(climb: $0) }, onCancel: { dismiss() })
            } else {
                unavailable
            }
        case .rehearsal:
            AskPage(done: 3, total: total, path: path, onBack: {
                if first == .rehearsal { dismiss() } else { move(to: ComingUp(situation) == nil ? .situation : .how) }
            }) {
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
            AskPage(done: 3, total: total, path: path, onBack: { move(to: .how) }, next: .init(ready: length != nil) { move(to: .worry) }) {
                AnyView(VStack(spacing: Space.close) {
                    Text("How much practice?").typography(.display).accessibilityAddTraits(.isHeader)
                    Text("One practice per day, whenever you have time. Breaks don't reset the plan.")
                        .typography(.body).foregroundStyle(Palette.inkSecondary)
                })
            } answers: {
                AnswerList(options: lengths.map { ($0, String(localized: "\($0.rawValue) practice days")) }, selected: length, path: path, moves: false) { length = $0 }
            }
        case .review:
            if let plan = preview, let steps = model.curriculum?.preparationSteps(of: plan), steps.count == plan.stepIDs.count {
                review(steps: steps)
            } else {
                unavailable
            }
        }
    }

    private var unavailable: some View {
        AskPage(done: 3, total: total, path: path, onBack: { move(to: .how) }) {
            AnyView(Text("This plan is unavailable").typography(.display).accessibilityAddTraits(.isHeader))
        } answers: {
            PrimaryButton(title: String(localized: "Choose another way"), path: path) { move(to: .how) }
            QuietButton(title: "Not now") { dismiss() }
        }
    }

    private var climbTag: LocalizedStringKey {
        switch access {
        case .locked, .lockedPath: count == 0 ? "Free" : "Pro"
        case .free(let left), .secondPath(let left): count <= left ? "Free" : "\(left) free"
        case .open: "Free"
        }
    }

    private func review(steps: [Challenge]) -> some View {
        AskPage(done: total, total: total, path: path, onBack: { move(to: .worry) }, mood: nil) {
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
                        if started { onAdded(nil) }
                    }
                }
            } else {
                Text("A little every day comes with Pro. Private rehearsals stay free.")
                    .typography(.caption).foregroundStyle(Palette.inkSecondary)
                PrimaryButton(title: String(localized: "See plans"), path: path) { buysDaily = true; showingPro = true }
            }
            QuietButton(title: "Not now") { dismiss() }
        }
    }

    private func wayButton(_ icon: BrandIcon.Kind, _ title: LocalizedStringKey, detail: LocalizedStringKey, tag: LocalizedStringKey,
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

    private var access: AddedPlanPage.Access {
        if again != nil { return model.purchases.checked && !model.purchases.hasPro ? .locked : .open }
        guard let plan else { return .open }
        let done = max(profile.progress(for: path).completedCount, plan.firstStep - 1)
        guard profile.stepsLeft(in: plan) > 0, model.purchases.checked, !model.purchases.hasPro else { return .open }
        switch profile.access(to: path, entitled: false) {
        case .locked: return .lockedPath
        case .second where done < 7: return .secondPath(7 - done)
        default: break
        }
        return done >= 7 ? .locked : .free(7 - done)
    }

    private func save(climb: Bool) {
        let day = day, worry = worry, path = path, situation = situation
        if climb, again != nil {
            Task { if await model.startRepeat(situation: situation, worry: worry, on: day) { onAdded(nil) } }
            return
        }
        Task { if await model.addEvent(situation: situation, worry: worry, on: day) { onAdded(climb ? path : nil) } }
    }
}

/// The plan, what it costs and what stays, before anything changes (boards 152 and 153).
private struct AddedPlanPage: View {
    enum Access: Equatable { case open, free(Int), secondPath(Int), locked, lockedPath }
    private var isLocked: Bool { access == .locked || access == .lockedPath }
    let profile: Profile
    let situation: PracticeSituation
    let path: Path
    let eventDay: Int?
    let days: Int?
    let count: Int
    let firstStep: Int
    /// The steps they've already climbed, once more. They earn nothing and move nothing.
    let isAgain: Bool
    /// The climb can still count down the days, free.
    let canCount: Bool
    let access: Access
    let onBack: () -> Void
    let onPlans: () -> Void
    let onAdd: (Bool) -> Void
    let onCancel: () -> Void
    @AccessibilityFocusState private var titleFocused: Bool

    private var switches: Bool { !isAgain && profile.selectedPath != path }

    var body: some View {
        VStack(spacing: 0) {
            BackButton(action: onBack)
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal, Inset.page)
            GeometryReader { geometry in
                ScrollView {
                    VStack(spacing: Space.section) {
                        Spacer(minLength: 0)
                        PipView(size: min(PipSize.large, max(PipSize.medium, geometry.size.height * 0.24)), mood: .encouraging)
                        VStack(spacing: Space.close) {
                            Text(heading).typography(.display).accessibilityAddTraits(.isHeader)
                                .accessibilityFocused($titleFocused)
                                // Larger than this, "presentation" is wider than the page and breaks in the middle.
                                .dynamicTypeSize(...DynamicTypeSize.accessibility2)
                            Text(when).typography(.body).foregroundStyle(Palette.inkSecondary)
                        }
                        .multilineTextAlignment(.center)
                        .fixedSize(horizontal: false, vertical: true)
                        facts
                        Spacer(minLength: 0)
                        actions
                    }
                    .padding(.horizontal, Inset.page)
                    .padding(.vertical, Space.close)
                    .frame(minHeight: geometry.size.height)
                }
                .scrollBounceBehavior(.basedOnSize)
            }
        }
        .onAppear { titleFocused = true }
    }

    private var heading: LocalizedStringKey {
        if count == 0 { return EventPhase.unscheduled.heading(for: situation).title }
        return switch situation {
        case .presentation: count == 1 ? "One step before your presentation" : "\(count) small steps to your presentation"
        case .interview: count == 1 ? "One step before your interview" : "\(count) small steps to your interview"
        case .conversation: count == 1 ? "One step before meeting people" : "\(count) small steps to meeting people"
        case .group: count == 1 ? "One step before your meeting" : "\(count) small steps to your meeting"
        case .boundary: count == 1 ? "One step before your conversation" : "\(count) small steps to your conversation"
        case .call: count == 1 ? "One step before your call" : "\(count) small steps to your call"
        }
    }
    private var when: String {
        guard let day = eventDay, let days else {
            return count > 0 ? String(localized: "One a day. Add the date when you know it.") : String(localized: "Add the date when you know it.")
        }
        var format = Date.FormatStyle.dateTime.weekday(.wide).day().month(.wide)
        format.timeZone = TimeZone(identifier: profile.timezoneID) ?? .current
        let name = (try? DayPolicy(timezoneID: profile.timezoneID).date(for: day))?.formatted(format) ?? ""
        return "\(name) · \(EventPhase.daysToGo(days))"
    }

    private var facts: some View {
        VStack(alignment: .leading, spacing: Space.beside) {
            if isLocked {
                FactRow(symbol: "lock.fill", color: Palette.goldText, tile: Palette.goldTint,
                        title: String(localized: "These steps come with Pro"),
                        detail: isAgain ? String(localized: "Private rehearsals in Practice stay free") : String(localized: "Your opening line on the day is free"))
            } else if isAgain {
                FactRow(symbol: "arrow.counterclockwise", path: path, title: String(localized: "The steps you know, once more"),
                        detail: String(localized: "For practice only. Your climb and sparks stay as they are."))
            } else if count > 0 {
                FactRow(symbol: "play.fill", path: path, title: String(localized: "On \(path.title)"),
                        detail: firstStep == 1 ? String(localized: "You start at step 1")
                            : String(localized: "You carry on at step \(max(firstStep, profile.progress(for: path).completedCount + 1))"))
            } else {
                FactRow(symbol: "flag.fill", path: path, title: String(localized: "On the day, your opening line"),
                        detail: String(localized: "Once, out loud, before you go in"))
            }
            if switches {
                Divider()
                FactRow(symbol: "checkmark", path: profile.selectedPath,
                        title: String(localized: "\(profile.selectedPath.title) stays saved"), detail: profile.keptText)
            } else if !isAgain, profile.progress(for: path).completedCount > 0 {
                Divider()
                FactRow(symbol: "checkmark", path: path, title: String(localized: "Your sparks and steps stay"), detail: profile.keptText)
            }
        }
        .padding(Inset.button)
        .cardSurface()
    }

    private var actions: some View {
        VStack(spacing: Space.beside) {
            if let price { Text(price).typography(.label).multilineTextAlignment(.center) }
            VStack(spacing: Space.close) {
                if isLocked {
                    PrimaryButton(title: String(localized: "See plans"), path: path, action: onPlans)
                    if canCount { QuietButton(title: "Just count down the days") { onAdd(false) } }
                    else { QuietButton(title: "Not now", action: onCancel) }
                } else {
                    PrimaryButton(title: isAgain ? String(localized: "Start these steps") : count > 0 ? String(localized: "Start climbing") : String(localized: "Count down the days"),
                                  path: path) { onAdd(count > 0) }
                    QuietButton(title: "Not now", action: onCancel)
                }
            }
        }
    }

    private var price: LocalizedStringKey? {
        if isAgain { return isLocked ? "You've done these once. Doing them again comes with Pro." : nil }
        return switch access {
        case .open: nil
        case .lockedPath: "Your two free paths are taken. \(path.title) comes with Pro."
        case .secondPath(let left): count <= left ? (count == 1 ? "It's free. This is your free second path." : "They're free. This is your free second path.") : "The first \(left) are free. This is your free second path."
        case .locked: "You've used the 7 free steps on \(path.title)."
        case .free(let left) where count <= left: count == 1 ? "It's free." : "They're all free."
        case .free(1): "The first one is free."
        case .free(let left): "The first \(left) are free."
        }
    }
}

/// On You: the way in, then the date (boards 150 and 154).
struct EventRow: View {
    let profile: Profile
    let phase: EventPhase?
    /// Getting ready a little every day, off the climb.
    let again: RepeatPlan?
    let today: Int
    let action: () -> Void
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    private var detail: String {
        if let again {
            return again.doneToday(today) ? String(localized: "Done for today. The next one is ready tomorrow.")
                : String(localized: "Day \(again.doneDays.count + 1) of \(again.stepIDs.count) is ready")
        }
        guard let phase, let event = profile.event else { return String(localized: "Plan a climb for an upcoming event") }
        guard case .counting = phase, let day = profile.event?.eventDay else { return phase == .today ? String(localized: "It's today") : phase.heading(for: event.situation).line }
        var format = Date.FormatStyle.dateTime.weekday(.abbreviated).day().month(.wide)
        format.timeZone = TimeZone(identifier: profile.timezoneID) ?? .current
        let name = (try? DayPolicy(timezoneID: profile.timezoneID).date(for: day))?.formatted(format) ?? ""
        return "\(name) · \(phase.heading(for: event.situation).line)"
    }

    var body: some View {
        let layout = dynamicTypeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: Space.close)) : AnyLayout(HStackLayout(spacing: Space.beside))
        let path = again.flatMap { ComingUp($0.situation)?.path } ?? (phase == nil ? nil : profile.event?.path) ?? profile.selectedPath
        Button(action: action) {
            layout {
                Image(systemName: "flag.fill").font(.subheadline.weight(.heavy))
                    .dynamicTypeSize(...DynamicTypeSize.xxxLarge)
                    .foregroundStyle(Palette.accent(for: path))
                    .frame(width: Metrics.iconTile, height: Metrics.iconTile)
                    .background(Palette.tint(for: path), in: RoundedRectangle(cornerRadius: Metrics.iconTileRadius))
                    .accessibilityHidden(true)
                VStack(alignment: .leading, spacing: Space.tight) {
                    Text(again.map { EventPhase.unscheduled.heading(for: $0.situation).title } ?? (phase == nil ? "Something coming up?" : EventPhase.unscheduled.heading(for: profile.event?.situation ?? .presentation).title)).typography(.cardTitle)
                    Text(detail).typography(.caption).foregroundStyle(Palette.inkSecondary)
                }
                .multilineTextAlignment(.leading)
                .fixedSize(horizontal: false, vertical: true)
                Spacer(minLength: 0)
                if !dynamicTypeSize.isAccessibilitySize {
                    Image(systemName: "chevron.right").font(.footnote.weight(.bold)).foregroundStyle(Palette.disabledMark)
                        .accessibilityHidden(true)
                }
            }
            .foregroundStyle(Palette.ink)
            .padding(Inset.card)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(Palette.card, in: RoundedRectangle(cornerRadius: Metrics.cardRadius))
            .contentShape(Rectangle())
        }
        .buttonStyle(PressableButtonStyle())
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier(again == nil ? "you.event" : "event.steps")
    }
}
