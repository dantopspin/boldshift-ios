import SwiftUI

/// Adding an event after setup, from You (DESIGN.md 29, boards 150–154): when, what
/// worries you, then the plan. Nothing is saved or switched before the last button.
struct AddEventView: View {
    let model: AppModel
    let profile: Profile
    /// The event is saved. A path when they chose to climb now; nil for countdown only.
    let onAdded: (_ climb: Path?) -> Void
    private enum Page { case situation, when, worry, plan }
    @State private var page = Page.situation
    @State private var choice: ComingUp?
    @State private var eventDay: Int?
    @State private var worry: EventWorry?
    @State private var showingPro = false
    @Environment(\.dismiss) private var dismiss
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private var situation: PracticeSituation { choice?.situation ?? .presentation }
    private var path: Path { choice?.path ?? profile.selectedPath }
    private var available: [ComingUp] {
        ComingUp.allCases.filter {
            model.curriculum?.addedEvent(for: profile, situation: $0.situation, worry: nil, eventDay: nil, today: today) != nil
        }
    }
    private var today: Int { model.day(for: profile) ?? 0 }
    /// The plans page draws the climb these steps are on, not the one they came from. Never saved.
    private var previewProfile: Profile {
        var copy = profile
        copy.selectedPath = path
        return copy
    }
    /// Past midnight on these pages, a day that has gone by counts as "not sure".
    private var day: Int? { eventDay.flatMap { $0 >= today ? $0 : nil } }
    private var plan: EventPlan? {
        guard choice != nil else { return nil }
        return model.curriculum?.addedEvent(for: profile, situation: situation, worry: worry, eventDay: day, today: today)
    }

    var body: some View {
        ZStack { screen.id(page).transition(.opacity) }
            .foregroundStyle(Palette.ink)
            .background(Palette.ground.ignoresSafeArea())
            .disabled(model.busy)
            .plansSheet(isPresented: $showingPro, model: model, profile: previewProfile,
                        reason: .event(situation, days: day.map { $0 - today }, steps: plan.map(profile.stepsLeft(in:)) ?? 0),
                        backTitle: "Back to my plan")
    }

    private func move(to next: Page) { withAnimation(Motion.change(reduceMotion)) { page = next } }

    @ViewBuilder private var screen: some View {
        switch page {
        case .situation:
            AskPage(done: 0, total: 3, path: profile.selectedPath, onBack: { dismiss() }, mood: .hiding, pipSize: PipSize.medium) {
                AnyView(Text("What's coming up?").typography(.display).accessibilityAddTraits(.isHeader))
            } answers: {
                AnswerList(options: available.map { ($0, $0.title) }, selected: choice, path: profile.selectedPath) {
                    choice = $0
                    eventDay = nil
                    worry = nil
                    move(to: .when)
                }
                if available.count < ComingUp.allCases.count {
                    Text("Some climbs are unavailable because their path is complete or earlier event steps are saved. Private rehearsals remain available in Practice.")
                        .typography(.label).foregroundStyle(Palette.inkSecondary).multilineTextAlignment(.center)
                }
                QuietButton(title: "Not now") { dismiss() }
            }
        case .when:
            AskPage(done: 1, total: 3, path: path, onBack: { move(to: .situation) }) {
                AnyView(Text("When is it?").typography(.display).accessibilityAddTraits(.isHeader))
            } answers: {
                EventCalendar(today: today, timezoneID: profile.timezoneID, selected: eventDay, path: path) {
                    eventDay = $0
                    move(to: .worry)
                }
                QuietButton(title: "Later, or not sure") { eventDay = nil; move(to: .worry) }
            }
        case .worry:
            AskPage(done: 2, total: 3, path: path, onBack: { move(to: .when) }, mood: .nervous) {
                AnyView(Text("What worries you most?").typography(.display).accessibilityAddTraits(.isHeader))
            } answers: {
                AnswerList(options: EventWorry.allCases.map { ($0, $0.title(for: situation)) }, selected: worry, path: path) {
                    worry = $0
                    move(to: .plan)
                }
                QuietButton(title: "Skip") { worry = nil; move(to: .plan) }
            }
        case .plan:
            if let plan {
                AddedPlanPage(profile: profile, plan: plan, days: day.map { $0 - today }, access: access(plan),
                              onBack: { move(to: .worry) }, onPlans: { showingPro = true },
                              onAdd: { save(climb: $0) }, onCancel: { dismiss() })
            } else {
                AskPage(done: 2, total: 3, path: path, onBack: { move(to: .worry) }) {
                    AnyView(Text("This plan is unavailable").typography(.display).accessibilityAddTraits(.isHeader))
                } answers: {
                    PrimaryButton(title: String(localized: "Choose another date"), path: path) { move(to: .when) }
                    QuietButton(title: "Not now") { dismiss() }
                }
            }
        }
    }

    private func access(_ plan: EventPlan) -> AddedPlanPage.Access {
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
        Task { if await model.addEvent(situation: situation, worry: worry, on: day) { onAdded(climb ? path : nil) } }
    }
}

/// The plan, what it costs and what stays, before anything changes (boards 152 and 153).
private struct AddedPlanPage: View {
    enum Access: Equatable { case open, free(Int), secondPath(Int), locked, lockedPath }
    private var isLocked: Bool { access == .locked || access == .lockedPath }
    let profile: Profile
    let plan: EventPlan
    let days: Int?
    let access: Access
    let onBack: () -> Void
    let onPlans: () -> Void
    let onAdd: (Bool) -> Void
    let onCancel: () -> Void
    @AccessibilityFocusState private var titleFocused: Bool

    private var path: Path { plan.path }
    private var count: Int { profile.stepsLeft(in: plan) }
    private var switches: Bool { profile.selectedPath != path }

    var body: some View {
        VStack(spacing: 0) {
            Button(action: onBack) {
                Image(systemName: "chevron.left")
                    .font(.body.weight(.bold))
                    .frame(width: Metrics.minTapTarget, height: Metrics.minTapTarget)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .padding(.leading, -Space.beside)
            .accessibilityLabel("Back")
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
        if count == 0 { return EventPhase.unscheduled.heading(for: plan.situation).title }
        return switch plan.situation {
        case .presentation: count == 1 ? "One step before your presentation" : "\(count) small steps to your presentation"
        case .interview: count == 1 ? "One step before your interview" : "\(count) small steps to your interview"
        case .conversation: count == 1 ? "One step before meeting people" : "\(count) small steps to meeting people"
        case .group: count == 1 ? "One step before your meeting" : "\(count) small steps to your meeting"
        case .boundary: count == 1 ? "One step before your conversation" : "\(count) small steps to your conversation"
        case .call: count == 1 ? "One step before your call" : "\(count) small steps to your call"
        }
    }
    private var when: String {
        guard let day = plan.eventDay, let days else {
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
                        detail: String(localized: "Your opening line on the day is free"))
            } else if count > 0 {
                FactRow(symbol: "play.fill", path: path, title: String(localized: "On \(path.title)"),
                        detail: plan.firstStep == 1 ? String(localized: "You start at step 1")
                            : String(localized: "You carry on at step \(max(plan.firstStep, profile.progress(for: path).completedCount + 1))"))
            } else {
                FactRow(symbol: "flag.fill", path: path, title: String(localized: "On the day, your opening line"),
                        detail: String(localized: "Once, out loud, before you go in"))
            }
            if switches {
                Divider()
                FactRow(symbol: "checkmark", path: profile.selectedPath,
                        title: String(localized: "\(profile.selectedPath.title) stays saved"), detail: profile.keptText)
            } else if profile.progress(for: path).completedCount > 0 {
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
                    QuietButton(title: "Just count down the days") { onAdd(false) }
                } else {
                    PrimaryButton(title: count > 0 ? String(localized: "Start climbing") : String(localized: "Count down the days"),
                                  path: path) { onAdd(count > 0) }
                    QuietButton(title: "Not now", action: onCancel)
                }
            }
        }
    }

    private var price: LocalizedStringKey? {
        switch access {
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
    let action: () -> Void
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    private var detail: String {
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
        let path = profile.event?.path ?? profile.selectedPath
        Button(action: action) {
            layout {
                Image(systemName: "flag.fill").font(.subheadline.weight(.heavy))
                    .dynamicTypeSize(...DynamicTypeSize.xxxLarge)
                    .foregroundStyle(Palette.accent(for: path))
                    .frame(width: Metrics.iconTile, height: Metrics.iconTile)
                    .background(Palette.tint(for: path), in: RoundedRectangle(cornerRadius: Metrics.iconTileRadius))
                    .accessibilityHidden(true)
                VStack(alignment: .leading, spacing: Space.tight) {
                    Text(phase == nil ? "Something coming up?" : EventPhase.unscheduled.heading(for: profile.event?.situation ?? .presentation).title).typography(.cardTitle)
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
        .accessibilityIdentifier("you.event")
    }
}
