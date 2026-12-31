import SwiftUI
import UniformTypeIdentifiers

struct PracticeView: View {
    let model: AppModel
    let preferred: PracticeSituation?
    /// The steps up to an event were added here: the climb is where they are.
    let onClimb: (Path) -> Void
    /// Only a recommendation actually matched to a step offers the hand-off.
    private func target(for recommendation: PracticeRecommendation?) -> RehearsalStepTarget? {
        guard let step = recommendation?.step, case .ready(let profile) = model.launch,
              let day = model.day(for: profile) else { return nil }
        return RehearsalStepTarget(challenge: step, today: day)
    }
    private var todayStep: Challenge? {
        guard case .ready(let profile) = model.launch, let day = model.day(for: profile),
              profile.availability(on: profile.selectedPath, today: day, entitled: model.purchases.hasPro) == .ready,
              let challenge = model.next(for: profile) else { return nil }
        return challenge
    }
    private var selectedPath: Path {
        if case .ready(let profile) = model.launch { return profile.selectedPath }
        return .social
    }
    private var recommendation: PracticeRecommendation? {
        guard case .ready(let profile) = model.launch else { return nil }
        return try? RehearsalLibrary.recommendation(for: profile, today: model.day(for: profile), step: todayStep,
                                                    curriculum: model.curriculum)
    }
    /// The situation chosen in onboarding, or the one that fits the current path.
    private func suggestion(for recommendation: PracticeRecommendation?) -> PracticeSituation {
        if let recommendation { return recommendation.script.situation }
        return RehearsalLibrary.compatibleSituation(preferred, for: selectedPath) ?? RehearsalLibrary.defaultSituation(for: selectedPath)
    }
    private enum PracticeCover: Identifiable {
        case own(OwnFlow), revisit(RevisitRow), summit(SummitPractice)
        var id: String {
            switch self {
            case .own(let flow): flow.id
            case .revisit(let row): "revisit-\(row.id)"
            case .summit(let practice): practice.script.id
            }
        }
    }
    @State private var cover: PracticeCover?
    @State private var eventCover: EventCover?

    private var chosen: PracticeSituation? {
        guard case .ready(let profile) = model.launch else { return preferred }
        return RehearsalLibrary.compatibleSituation(profile.preferredSituation ?? preferred, for: selectedPath)
    }
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    var body: some View {
        NavigationStack {
            ScrollView {
                TimelineView(.periodic(from: .now, by: 60)) { context in
                    practiceContent(now: context.date)
                }
                .padding(.horizontal, Inset.page)
                .padding(.top, Space.close)
                .padding(.bottom, Space.section)
            }
            .foregroundStyle(Palette.ink)
            .clippedBelowStatusBar()
            .background(Palette.ground.ignoresSafeArea())
            .toolbar(.hidden, for: .navigationBar)
        }
        .fullScreenCover(item: $cover) { item in
            Group {
                switch item {
                case .own(let flow): OwnChallengeFlow(model: model, flow: flow)
                case .revisit(let row):
                    NavigationStack {
                        RehearsalView(situation: row.script.situation, path: row.suggestion.path, script: row.script,
                                      onRevisitPractised: { model.practisedRevisit(row.suggestion) })
                    }
                case .summit(let practice):
                    NavigationStack {
                        RehearsalView(situation: practice.script.situation, path: practice.exercise.path,
                                      script: practice.script)
                    }
                }
            }
            .holdClimbRoute(model)
        }
        .eventCover($eventCover, model: model, onClimb: onClimb)
    }

    private func practiceContent(now: Date) -> some View {
        let program = ready
        let recommended = program == nil ? recommendation : program.flatMap { preparationRecommendation($0, now: now) }
        let suggested = program?.situation ?? suggestion(for: recommended)
        return VStack(alignment: .leading, spacing: Space.peer) {
            ScreenTitle("Practice", subtitle: String(localized: "Try it here first. Nothing is recorded."))
            // One main card: today's practice for what's coming up, or Pip's suggestion.
            if let program {
                readyCard(program)
                ownCard
                rehearsalRow(suggested, recommendation: recommended)
            } else if let practice = summitPractice(now: now) {
                summitPracticeCard(practice)
                rehearsalRow(suggested, recommendation: recommended)
                ownCard
                comingUpRow
            } else {
                suggestedCard(suggested, recommendation: recommended)
                ownCard
                comingUpRow
            }
            if let row = suggestedRevisit(now: now, recommendation: recommended) {
                suggestedRevisitRow(row)
            }
            NavigationLink { MorePracticeView(model: model, path: selectedPath, chosen: chosen) } label: {
                Text("More to practise").typography(.button).underline()
                    .foregroundStyle(Palette.accent(for: selectedPath))
                    .frame(maxWidth: .infinity, minHeight: Metrics.minTapTarget)
                    .contentShape(Rectangle())
            }
            .buttonStyle(PressableButtonStyle())
            .accessibilityIdentifier("practice.more")
        }
    }

    private func summitPractice(now: Date) -> SummitPractice? {
        guard case .ready(let profile) = model.launch, let curriculum = model.curriculum,
              let day = model.day(for: profile, date: now) else { return nil }
        return RehearsalLibrary.summitPractice(for: profile, today: day, curriculum: curriculum)
    }

    /// No extra journey target. Present the script chosen at the time of the tap
    /// through our existing cover, so midnight cannot replace an open rehearsal.
    private func summitPracticeCard(_ practice: SummitPractice) -> some View {
        VStack(alignment: .leading, spacing: Space.beside) {
            pipHeading(Text("Beyond the summit"), title: practice.exercise.title, mood: .happy)
            if let skill = practice.exercise.skill {
                Text("Skill: \(skill.title)").typography(.label).foregroundStyle(Palette.ink)
            }
            Text("A private exercise you didn't meet on the climb. There's another one tomorrow.")
                .typography(.body).foregroundStyle(Palette.inkSecondary)
                .fixedSize(horizontal: false, vertical: true)
            Button("Practise with Pip") { cover = .summit(practice) }
                .buttonStyle(PrimaryFillStyle(path: practice.exercise.path))
                .accessibilityIdentifier("practice.summit.start")
        }
        .padding(Inset.card)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Palette.goldTint, in: RoundedRectangle(cornerRadius: Metrics.cardRadius))
    }

    private func preparationRecommendation(_ plan: RepeatPlan, now: Date) -> PracticeRecommendation? {
        guard case .ready(let profile) = model.launch, let curriculum = model.curriculum,
              let day = model.day(for: profile, date: now) else { return nil }
        return try? RehearsalLibrary.recommendation(for: plan, profile: profile, today: day, curriculum: curriculum)
    }

    /// What they're getting ready for, a day at a time.
    private var openPlan: RepeatPlan? {
        guard case .ready(let profile) = model.launch, let today = model.day(for: profile) else { return nil }
        return profile.openRepeat(today: today)
    }
    /// The same, while today's practice is still to do and open to them.
    private var ready: RepeatPlan? {
        guard let openPlan, case .ready(let profile) = model.launch, let today = model.day(for: profile),
              !openPlan.doneToday(today), !model.purchases.checked || model.purchases.hasPro else { return nil }
        return openPlan
    }

    private func readyCard(_ plan: RepeatPlan) -> some View {
        let day = plan.doneDays.count + 1, count = plan.stepIDs.count
        return VStack(alignment: .leading, spacing: Space.beside) {
            pipHeading(Text("\(Text(EventPhase.unscheduled.heading(for: plan.situation).title)) · Day \(day) of \(count)"), title: model.curriculum?.nextStep(of: plan)?.title ?? plan.situation.title, mood: .determined)
            ProgressView(value: Double(plan.doneDays.count), total: Double(count))
                .tint(Palette.gold)
                .accessibilityLabel("\(plan.doneDays.count) of \(count) done")
            Button("Start day \(day)") { eventCover = .steps(plan) }
                .buttonStyle(PrimaryFillStyle(path: selectedPath))
                .disabled(model.busy)
                .accessibilityIdentifier("event.steps")
        }
        .padding(Inset.card)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Palette.goldTint, in: RoundedRectangle(cornerRadius: Metrics.cardRadius))
    }

    private func rehearsalRow(_ situation: PracticeSituation, recommendation: PracticeRecommendation?) -> some View {
        RehearsalLink(style: PressableButtonStyle()) {
            RehearsalView(situation: situation, path: selectedPath, script: recommendation?.script,
                          today: target(for: recommendation), onGoToStep: { model.requestRehearsedStep($0, line: $1) })
        } label: {
            PracticeRow(icon: situation.icon, path: selectedPath, title: recommendation?.script.title ?? situation.title,
                        detail: rehearsalRowDetail(recommendation))
                .padding(Inset.card)
                .cardSurface()
        }
        .accessibilityIdentifier("practice.rehearsal")
    }

    /// One optional practice for a real hard-rated completion, not a new queue.
    /// An active preparation plan or active journey attempt takes precedence.
    private func suggestedRevisit(now: Date, recommendation: PracticeRecommendation?) -> RevisitRow? {
        guard case .ready(let profile) = model.launch, let curriculum = model.curriculum,
              let day = model.day(for: profile, date: now), profile.openRepeat(today: day) == nil else { return nil }
        let path = profile.selectedPath
        let progress = profile.progress(for: path)
        guard progress.attempt?.dayOrdinal != day else { return nil }
        if profile.event?.path == path, let phase = profile.eventPhase(today: day) {
            switch phase {
            case .today: return nil
            case .counting(let days) where days <= 2: return nil
            default: break
            }
        }
        let suggestions = progress.suggestedRevisits(today: day, preferences: model.revisitPreferences,
            preferred: RehearsalLibrary.compatibleSituation(profile.preferredSituation, for: path),
            context: recommendation?.script.situation, curriculum: curriculum)
        return RevisitRow.resolve(suggestions, profile: profile, curriculum: curriculum).first
    }

    private func suggestedRevisitRow(_ row: RevisitRow) -> some View {
        VStack(alignment: .leading, spacing: Space.tight) {
            Eyebrow("Try one again")
            HStack(spacing: Space.close) {
                Button { cover = .revisit(row) } label: {
                    PracticeRow(icon: .growth, path: row.suggestion.path, title: row.script.title,
                                detail: "You said step \(row.step) felt too hard")
                }
                .buttonStyle(PressableButtonStyle())
                .accessibilityIdentifier("practice.revisit.home.\(row.id)")
                RevisitOptionsMenu(model: model, row: row, prefix: "practice.revisit.home.options")
            }
        }
        .padding(Inset.card)
        .cardSurface()
    }

    private var waitingEvent: EventPlan? {
        guard case .ready(let profile) = model.launch, let today = model.day(for: profile), profile.eventPhase(today: today) != nil,
              let event = profile.event, event.eventDay.map({ $0 >= today }) ?? true else { return nil }
        return event
    }

    /// The way into getting ready, or how today went once it's done. One plan at a time.
    @ViewBuilder private var comingUpRow: some View {
        if let openPlan, case .ready(let profile) = model.launch, let today = model.day(for: profile) {
            EventRow(profile: profile, phase: nil, again: openPlan, today: today) { eventCover = .steps(openPlan) }
                .disabled(model.busy)
        } else {
            // The climb is for it already: what's left is another way to get ready, not the same question.
            let event = waitingEvent
            Button { eventCover = event.map(EventCover.practise) ?? .add } label: {
                PracticeRow(icon: .interview, path: selectedPath,
                            title: event.map { EventPhase.today.heading(for: $0.situation).line } ?? String(localized: "Something coming up?"),
                            detail: event == nil ? "A talk, an interview, a call" : "More ways to get ready")
                    .padding(Inset.card)
                    .cardSurface()
            }
            .buttonStyle(PressableButtonStyle())
            .disabled(model.busy)
            .accessibilityIdentifier("practice.comingUp")
        }
    }

    /// Right under Pip's suggestion. Straight to the question the first time; their list once there's something in it.
    @ViewBuilder private var ownCard: some View {
        if case .ready(let profile) = model.launch {
            if profile.personalPractices.isEmpty {
                Button { cover = .own(.add) } label: { ownLabel("Something you keep putting off?") }
                    .buttonStyle(PressableButtonStyle())
            } else {
                let open = profile.openChallenges.first
                NavigationLink { OwnChallengesView(model: model) } label: {
                    ownLabel(open.map { $0.isUnderWay ? "Doing it now: \($0.fullTitle)" : $0.isFromFriend ? "With your friend: \($0.fullTitle)" : "Waiting: \($0.fullTitle)" } ?? "Add another one")
                }
                .buttonStyle(PressableButtonStyle())
            }
        }
    }

    private func ownLabel(_ detail: LocalizedStringKey) -> some View {
        PracticeRow(icon: .write, path: selectedPath, title: String(localized: "Your own challenge"), detail: detail)
            .padding(Inset.card)
            .cardSurface()
    }

    private func suggestedCard(_ situation: PracticeSituation, recommendation: PracticeRecommendation?) -> some View {
        VStack(alignment: .leading, spacing: Space.beside) {
            pipHeading(Text(recommendation?.step == nil ? "Suggested for you" : "For today's step"),
                       title: recommendation?.script.title ?? situation.title, mood: .happy)
            Text(recommendationDetail(recommendation))
                .typography(.body).foregroundStyle(Palette.inkSecondary)
                .accessibilityIdentifier("practice.recommendation.reason")
                .fixedSize(horizontal: false, vertical: true)
            RehearsalLink(style: PrimaryFillStyle(path: selectedPath)) {
                RehearsalView(situation: situation, path: selectedPath, script: recommendation?.script,
                              today: target(for: recommendation), onGoToStep: { model.requestRehearsedStep($0, line: $1) })
            } label: {
                Text("Practise with Pip")
            }
        }
        .padding(Inset.card)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Palette.goldTint, in: RoundedRectangle(cornerRadius: Metrics.cardRadius))
    }

    /// Pip beside the title, or above it at accessibility sizes.
    private func pipHeading(_ eyebrow: Text, title: String, mood: PipView.Mood) -> some View {
        let layout = dynamicTypeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: Space.beside)) : AnyLayout(HStackLayout(spacing: Space.beside))
        return layout {
            PipView(size: PipSize.small, mood: mood)
            VStack(alignment: .leading, spacing: Space.tight) {
                eyebrow.typography(.caption).textCase(.uppercase).tracking(0.5).foregroundStyle(Palette.goldText)
                // A long word still fits on one line at the largest size.
                Text(title).typography(.title).dynamicTypeSize(...DynamicTypeSize.accessibility4)
            }
            .fixedSize(horizontal: false, vertical: true)
        }
    }

    private func rehearsalRowDetail(_ recommendation: PracticeRecommendation?) -> LocalizedStringKey {
        if recommendation?.reason == .preparationPlan {
            if case .stepSkill(let skill) = recommendation?.focus { return "For your preparation · \(skill.title)" }
            return "For your preparation"
        }
        if case .stepSkill(let skill) = recommendation?.focus {
            return "For today's step · \(skill.title)"
        }
        return recommendation?.step == nil ? "Suggested for you" : "A rehearsal for today's step"
    }

    private func recommendationDetail(_ recommendation: PracticeRecommendation?) -> String {
        guard let recommendation else { return String(localized: "A rehearsal for your current path.") }
        let first: String
        if let step = recommendation.step {
            if case .stepSkill(let skill) = recommendation.focus {
                first = String(localized: "For step \(step.day), \(step.title). Skill: \(skill.title).")
            } else {
                first = String(localized: "Goes with step \(step.day), \(step.title).")
            }
        } else {
            switch recommendation.focus {
            case .eventConcern(let concern):
                first = String(localized: "For your upcoming event · \(concern.title(for: recommendation.script.situation)).")
            case .practiceVariety:
                // The title above names it already.
                first = String(localized: "A skill you haven't practised much lately.")
            case .stepSkill, nil:
                switch recommendation.reason {
                case .upcomingEvent: first = String(localized: "For your upcoming event.")
                case .preparationPlan: first = String(localized: "For your preparation.")
                case .preferredSituation: first = String(localized: "You chose this situation.")
                case .returning, .gentlerPractice: first = ""
                case .pathDefault: first = String(localized: "A rehearsal for your current path.")
                }
            }
        }
        let pace: String
        if recommendation.reason == .returning {
            pace = String(localized: "Welcome back. One private part, with no need to catch up.")
        } else if recommendation.script.steps.count == 1 {
            pace = String(localized: "One short private part, at your own pace.")
        } else {
            pace = ""
        }
        return [first, pace].filter { !$0.isEmpty }.joined(separator: " ")
    }

}

/// Everything else to practise, one page away: every situation, and what their own steps left behind.
private struct MorePracticeView: View {
    let model: AppModel
    let path: Path
    /// The situation picked in onboarding comes first.
    let chosen: PracticeSituation?

    var body: some View {
        ScrollView {
            // Lessons and hard steps come back after a day or two, so the page follows the day.
            TimelineView(.periodic(from: .now, by: 60)) { context in
                VStack(alignment: .leading, spacing: Space.section) {
                    VStack(alignment: .leading, spacing: Space.beside) {
                        Eyebrow("Rehearse a situation")
                        group {
                            ForEach(situations, id: \.self) { situation in
                                row(situation.icon, situation.title, situation == chosen ? "You chose this" : nil,
                                    id: "practice.situation.\(situation.rawValue)", last: situation == situations.last) {
                                    SituationView(situation: situation, path: path)
                                }
                            }
                        }
                    }
                    if case .ready(let profile) = model.launch, let curriculum = model.curriculum,
                       let day = model.day(for: profile, date: context.date) {
                        fromSteps(profile: profile, curriculum: curriculum, day: day)
                    }
                }
                .padding(.horizontal, Inset.page)
                .padding(.vertical, Space.section)
            }
        }
        .foregroundStyle(Palette.ink)
        .background(Palette.ground.ignoresSafeArea())
        .navigationTitle("More to practise")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar(.visible, for: .navigationBar)
    }

    private var situations: [PracticeSituation] {
        PracticeSituation.allCases.filter { $0 == chosen } + PracticeSituation.allCases.filter { $0 != chosen }
    }

    private enum Own: Hashable { case again, lessons, prepared, explore }

    @ViewBuilder private func fromSteps(profile: Profile, curriculum: Curriculum, day: Int) -> some View {
        let progress = profile.progress(for: path)
        let lessons = curriculum.earnedLessons(profile: profile, today: day)
        let hard = progress.hardRevisits(today: day)
        let past = profile.repeatPlans.filter { !$0.isOpen(today: day) }
        let own: [Own] = [hard.isEmpty ? nil : .again, lessons.isEmpty ? nil : .lessons,
                          past.isEmpty ? nil : .prepared, progress.reachedSummit ? .explore : nil].compactMap(\.self)
        if !own.isEmpty {
            VStack(alignment: .leading, spacing: Space.beside) {
                Eyebrow("From your steps")
                group {
                    ForEach(own, id: \.self) { item in
                        let last = item == own.last
                        switch item {
                        case .again:
                            row(.growth, String(localized: "Try one again"), "Steps that felt too hard, in private", id: "practice.again", last: last) {
                                RevisitsView(model: model, path: path)
                            }
                        case .lessons:
                            row(.practice, String(localized: "Your lesson ideas"), "Choices from finished lessons", id: "practice.lessonIdeas", last: last) {
                                LessonReviewLibrary(lessons: lessons, suggested: curriculum.suggestedLessonReview(profile: profile, today: day))
                            }
                        case .prepared:
                            row(.interview, String(localized: "What you've prepared for"), nil, id: "practice.prepared", last: last) {
                                PreparedView(model: model, profile: profile, plans: past, today: day)
                            }
                        case .explore:
                            row(.climb, String(localized: "More to explore"), "Exercises you didn't meet on the way", id: "practice.explore", last: last) {
                                ExtraPracticeView(profile: profile, curriculum: curriculum)
                            }
                        }
                    }
                }
            }
        }
    }

    private func group(@ViewBuilder _ rows: () -> some View) -> some View {
        VStack(spacing: 0, content: rows).padding(.horizontal, Inset.card).cardSurface()
    }

    private func row(_ icon: BrandIcon.Kind, _ title: String, _ detail: LocalizedStringKey?, id: String, last: Bool,
                     @ViewBuilder destination: () -> some View) -> some View {
        VStack(spacing: 0) {
            NavigationLink(destination: destination) {
                PracticeRow(icon: icon, path: path, title: title, detail: detail).padding(.vertical, Space.beside)
            }
            .buttonStyle(PressableButtonStyle())
            .accessibilityIdentifier(id)
            if !last { Divider() }
        }
    }
}

/// An icon, what it is and one line about it. The surface around it belongs to the page.
private struct PracticeRow: View {
    let icon: BrandIcon.Kind
    let path: Path
    let title: String
    var detail: LocalizedStringKey?
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    var body: some View {
        let large = dynamicTypeSize.isAccessibilitySize
        let layout = large ? AnyLayout(VStackLayout(alignment: .leading, spacing: Space.close)) : AnyLayout(HStackLayout(spacing: Space.beside))
        layout {
            IconTile(kind: icon, path: path)
            VStack(alignment: .leading, spacing: Space.tight) {
                Text(title).typography(.cardTitle).dynamicTypeSize(...DynamicTypeSize.accessibility4)
                if let detail { Text(detail).typography(.caption).foregroundStyle(Palette.inkSecondary) }
            }
            .multilineTextAlignment(.leading)
            .fixedSize(horizontal: false, vertical: true)
            if !large {
                Spacer(minLength: 0)
                Image(systemName: "chevron.right").font(.footnote.weight(.bold)).foregroundStyle(Palette.disabledMark)
                    .accessibilityHidden(true)
            }
        }
        .foregroundStyle(Palette.ink)
        .frame(maxWidth: .infinity, minHeight: Metrics.minTapTarget, alignment: .leading)
        .contentShape(Rectangle())
        .accessibilityElement(children: .combine)
    }
}

/// Steps they rated too hard, to try again in private.
private struct RevisitsView: View {
    let model: AppModel
    let path: Path
    @State private var selected: RevisitRow?
    @State private var expanded = false

    var body: some View {
        ScrollView {
            if case .ready(let profile) = model.launch, let curriculum = model.curriculum, let day = model.day(for: profile) {
                let progress = profile.progress(for: path)
                let step = profile.availability(on: path, today: day, entitled: model.purchases.hasPro) == .ready ? model.next(for: profile) : nil
                let context = try? RehearsalLibrary.recommendation(for: profile, today: day, step: step, curriculum: curriculum)
                let suggested = progress.suggestedRevisits(today: day, preferences: model.revisitPreferences,
                    preferred: RehearsalLibrary.compatibleSituation(profile.preferredSituation, for: path),
                    context: context?.script.situation, curriculum: curriculum)
                list(suggestions: RevisitRow.resolve(suggested, profile: profile, curriculum: curriculum),
                     all: RevisitRow.resolve(progress.hardRevisits(today: day), profile: profile, curriculum: curriculum))
                    .padding(.horizontal, Inset.page)
                    .padding(.vertical, Space.section)
            }
        }
        .foregroundStyle(Palette.ink)
        .background(Palette.ground.ignoresSafeArea())
        .navigationTitle("Try one again")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar(.visible, for: .navigationBar)
        .fullScreenCover(item: $selected) { item in
            NavigationStack {
                RehearsalView(situation: item.script.situation, path: item.suggestion.path, script: item.script,
                              onRevisitPractised: { model.practisedRevisit(item.suggestion) })
            }
            .holdClimbRoute(model)
        }
    }

    private func list(suggestions: [RevisitRow], all: [RevisitRow]) -> some View {
        VStack(alignment: .leading, spacing: Space.beside) {
            ForEach(suggestions) { item in revisitRow(item, suggested: true) }
            if suggestions.isEmpty {
                Text("No suggested revisits right now. You can revisit a past step whenever you want.")
                    .typography(.caption).foregroundStyle(Palette.inkSecondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            let other = all.filter { item in !suggestions.contains { $0.id == item.id } }
            if !other.isEmpty {
                DisclosureGroup(isExpanded: $expanded) {
                    VStack(spacing: Space.close) {
                        ForEach(other) { item in revisitRow(item, suggested: false) }
                    }
                    .padding(.top, Space.close)
                } label: {
                    Text("Other difficult steps").typography(.label)
                }
                .padding(Inset.card)
                .cardSurface()
            }
            if model.revisitPreferences.hasChoices(for: path) {
                Button("Reset revisit suggestions") { model.resetRevisits(path: path) }
                    .typography(.caption).foregroundStyle(Palette.accent(for: path))
                    .frame(minHeight: Metrics.minTapTarget)
                    .disabled(model.busy)
            }
            Text("No pressure. Trying again never changes your progress.")
                .typography(.caption).foregroundStyle(Palette.inkSecondary)
        }
    }

    private func revisitRow(_ item: RevisitRow, suggested: Bool) -> some View {
        HStack(spacing: Space.close) {
            Button { selected = item } label: {
                HStack(spacing: Space.beside) {
                    Text("\(item.step)").typography(.label).foregroundStyle(Palette.goldText)
                        .frame(width: Metrics.iconTile, height: Metrics.iconTile)
                        .background(Palette.goldTint, in: RoundedRectangle(cornerRadius: Metrics.iconTileRadius))
                        .accessibilityHidden(true)
                    VStack(alignment: .leading, spacing: Space.tight) {
                        Text(item.script.title).typography(.label).foregroundStyle(Palette.ink)
                            .multilineTextAlignment(.leading)
                        Text("You said step \(item.step) felt too hard").typography(.caption).foregroundStyle(Palette.inkSecondary)
                            .multilineTextAlignment(.leading)
                    }
                    Spacer(minLength: 0)
                    Image(systemName: "chevron.right").font(.footnote.weight(.bold)).foregroundStyle(Palette.disabledMark)
                        .accessibilityHidden(true)
                }
                .frame(minHeight: Metrics.minTapTarget)
            }
            .buttonStyle(PressableButtonStyle())
            .accessibilityIdentifier("practice.revisit.\(item.id)")
            if suggested { RevisitOptionsMenu(model: model, row: item) }
        }
        .padding(Inset.card)
        .cardSurface()
    }
}

/// Shared resolved history and display controls. Both surfaces respect the
/// exact same cooldown and hide/reset preferences.
private struct RevisitRow: Identifiable {
    let suggestion: RevisitSuggestion
    let step: Int
    let script: RehearsalScript
    var id: Int { suggestion.id }

    static func resolve(_ items: [RevisitSuggestion], profile: Profile, curriculum: Curriculum) -> [Self] {
        items.compactMap { item in
            let progress = profile.progress(for: item.path)
            guard let index = progress.completions.firstIndex(where: { $0.challengeID == item.challengeID }),
                  let script = try? RehearsalLibrary.revisit(challengeID: item.challengeID, path: item.path,
                                                             profile: profile, curriculum: curriculum) else { return nil }
            return Self(suggestion: item, step: index + 1, script: script)
        }
    }
}

private struct RevisitOptionsMenu: View {
    let model: AppModel
    let row: RevisitRow
    var prefix = "practice.revisit.options"

    var body: some View {
        Menu {
            Button("Suggest again in a week") { model.chooseRevisit(.postpone, step: row.suggestion) }
            Button("Hide this suggestion") { model.chooseRevisit(.hide, step: row.suggestion) }
        } label: {
            Image(systemName: "ellipsis.circle").typography(.label)
                .foregroundStyle(Palette.inkSecondary)
                .frame(minWidth: Metrics.minTapTarget, minHeight: Metrics.minTapTarget)
        }
        .accessibilityLabel("Options for \(row.script.title)")
        .accessibilityIdentifier("\(prefix).\(row.id)")
        .disabled(model.busy)
    }
}

/// Opens a rehearsal the one way it opens anywhere: full screen, without tabs (DESIGN.md §5.4).
private struct RehearsalLink<Style: ButtonStyle, Label: View>: View {
    let style: Style
    @ViewBuilder let rehearsal: () -> RehearsalView
    @ViewBuilder let label: () -> Label
    @State private var open = false
    @Environment(AppModel.self) private var model: AppModel?
    var body: some View {
        // The style stays on the button, so it never reaches the buttons inside the rehearsal.
        Button { open = true } label: { label() }
            .buttonStyle(style)
            .fullScreenCover(isPresented: $open) { NavigationStack { rehearsal() }.holdClimbRoute(model) }
    }
}

extension PracticeSituation {
    var icon: BrandIcon.Kind {
        switch self {
        case .conversation: .practice
        case .group: .group
        case .call: .phone
        case .presentation: .present
        case .boundary: .boundary
        case .interview: .interview
        }
    }
}

/// The journal as a named text file when saved to Files, plain text when sent to Notes or Mail.
private struct JournalExport: Transferable {
    let text: String
    static var transferRepresentation: some TransferRepresentation {
        DataRepresentation(exportedContentType: .utf8PlainText) { Data($0.text.utf8) }
            .suggestedFileName("BoldShift journal.txt")
    }
}

struct ReflectionTarget: Identifiable {
    let path: Path
    let completion: Completion
    var id: Int { completion.challengeID }
}

private extension ReflectionMood {
    var title: String {
        switch self {
        case .positive: String(localized: "Positive")
        case .calm: String(localized: "Calm")
        case .mixed: String(localized: "Mixed")
        case .difficult: String(localized: "Difficult")
        }
    }
}

/// Growth as in mockup 5: one stats card with the camp bar, this month with a spark
/// for each practised day, and the latest journal entry.
struct GrowthView: View {
    let model: AppModel
    let profile: Profile
    private enum Sheet: Identifiable {
        case note(ReflectionTarget), moment
        var id: String {
            switch self {
            case .note(let target): "note-\(target.id)"
            case .moment: "moment"
            }
        }
    }
    @State private var sheet: Sheet?
    @State private var sharing = false
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    private var path: Path { profile.selectedPath }
    private var progress: PathProgress { profile.progress(for: path) }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: Space.peer) {
                    ScreenTitle("Growth", subtitle: path.title)
                    TimelineView(.periodic(from: .now, by: 60)) { context in
                        VStack(spacing: Space.peer) {
                            statsCard(now: context.date)
                            skillsCard(now: context.date)
                            preparationHistory(now: context.date)
                            let checks = progress.nerveChecks
                            if !checks.isEmpty { NervesCard(checks: checks, path: path) }
                            MonthCalendar(model: model, profile: profile, now: context.date)
                        }
                    }
                    momentsCard
                    photoRow.padding(.top, Space.beside)
                    journal.padding(.top, Space.beside)
                }
                .padding(.horizontal, Inset.page)
                .padding(.top, Space.close)
                .padding(.bottom, Space.section)
            }
            .foregroundStyle(Palette.ink)
            .clippedBelowStatusBar()
            .background(Palette.ground.ignoresSafeArea())
            .toolbar(.hidden, for: .navigationBar)
            .sheet(item: $sheet) { current in
                switch current {
                case .note(let target): ReflectionEditor(model: model, target: target).holdClimbRoute(model)
                case .moment: BraveMomentSheet(model: model, path: path).holdClimbRoute(model)
                }
            }
            .fullScreenCover(isPresented: $sharing) {
                ShareMomentView(moment: ShareMoment(count: progress.completedCount, step: model.stepTitle(progress.completedCount, profile: profile)), path: path)
                    .holdClimbRoute(model)
            }
        }
    }

    /// Paid preparation contributes to skill history even while a plan is
    /// running. The same read-only history is available from Growth and Practice.
    @ViewBuilder private func preparationHistory(now: Date) -> some View {
        if model.curriculum != nil, let today = model.day(for: profile, date: now) {
            let plans = profile.repeatPlans.filter { !$0.doneDays.isEmpty }
            if !plans.isEmpty {
                NavigationLink {
                    PreparedView(model: model, profile: profile, plans: plans, today: today)
                } label: {
                    PracticeRow(icon: .interview, path: path,
                                title: String(localized: "What you've prepared for"),
                                detail: "Your completed preparation practices")
                        .padding(Inset.card)
                        .cardSurface()
                }
                .buttonStyle(PressableButtonStyle())
                .accessibilityIdentifier("growth.prepared")
            }
        }
    }

    /// What they've been practising, by name, on every path. Hidden until there's something to name.
    @ViewBuilder private func skillsCard(now: Date) -> some View {
        if let curriculum = model.curriculum, let today = model.day(for: profile, date: now) {
            let month = curriculum.practiceMonth(profile, today: today)
            let all = curriculum.skillsPractised(profile, today: today)
            if !all.isEmpty {
                VStack(alignment: .leading, spacing: Space.beside) {
                    VStack(alignment: .leading, spacing: Space.tight) {
                        Eyebrow("Skills · last 30 days")
                        if month.steps > 0 { Text(monthLine(month)).typography(.caption).foregroundStyle(Palette.inkSecondary) }
                    }
                    .fixedSize(horizontal: false, vertical: true)
                    if month.skills.isEmpty {
                        Text("Nothing new to name here. Everything you've practised is kept.")
                            .typography(.body).foregroundStyle(Palette.inkSecondary).fixedSize(horizontal: false, vertical: true)
                    }
                    ForEach(month.skills.prefix(3), id: \.skill) { SkillLine(name: $0.skill.title, detail: $0.times) }
                    NavigationLink("All skills") { SkillsView(model: model, profile: profile, skills: all) }
                        .buttonStyle(SecondaryFillStyle())
                        .padding(.top, Space.tight)
                }
                .padding(Inset.card)
                .frame(maxWidth: .infinity, alignment: .leading)
                .cardSurface()
                .accessibilityElement(children: .contain)
                .accessibilityIdentifier("growth.skills")
            }
        }
    }

    private func monthLine(_ month: PracticeMonth) -> String {
        [month.interaction > 0 ? String(localized: "\(month.interaction) with people") : nil,
         month.inPrivate > 0 ? String(localized: "\(month.inPrivate) in private") : nil,
         month.preparation > 0 ? String(localized: "\(month.preparation) to prepare") : nil,
         month.general > 0 ? String(localized: "\(month.general) other") : nil,
         month.before.map { String(localized: "\($0) in the 30 days before") }]
            .compactMap(\.self).joined(separator: " · ")
    }

    /// Courage outside the steps, on any path: the two newest, all of them, and a way to add one.
    private var momentsCard: some View {
        let moments = Array(profile.braveMoments.suffix(2).reversed())
        return VStack(alignment: .leading, spacing: Space.beside) {
            Eyebrow("Brave moments")
            if moments.isEmpty {
                Text("Did something that took nerve, planned or not? Keep it here. It lights a spark too.")
                    .typography(.body).foregroundStyle(Palette.inkSecondary).fixedSize(horizontal: false, vertical: true)
            }
            ForEach(moments) { moment in
                BraveMomentRow(title: moment.title, detail: model.formattedDate(for: profile, day: moment.day) ?? "")
            }
            let layout = dynamicTypeSize.isAccessibilitySize
                ? AnyLayout(VStackLayout(spacing: Space.beside)) : AnyLayout(HStackLayout(spacing: Space.beside))
            layout {
                if !moments.isEmpty {
                    NavigationLink("See all") { BraveMomentsView(model: model) }.buttonStyle(SecondaryFillStyle())
                }
                Button("Add a moment") { sheet = .moment }.buttonStyle(SecondaryFillStyle())
            }
            .padding(.top, Space.tight)
        }
        .padding(Inset.card)
        .frame(maxWidth: .infinity, alignment: .leading)
        .cardSurface()
    }

    /// "Where you were brave": the photos kept when finishing steps, as a row of prints.
    @ViewBuilder private var photoRow: some View {
        let steps = model.photoSteps(path: path, in: progress.completions)
        if !steps.isEmpty {
            VStack(alignment: .leading, spacing: Space.beside) {
                Eyebrow("Where you were brave")
                ScrollView(.horizontal) {
                    LazyHStack(spacing: Space.beside) {
                        ForEach(Array(steps.enumerated()), id: \.element.challengeID) { index, completion in
                            SavedPhotoPreview(model: model, path: path, challengeID: completion.challengeID, pixels: 640) { photo, finished in
                                Button { sheet = .note(ReflectionTarget(path: path, completion: completion)) } label: {
                                    PolaroidPhoto(image: photo, caption: caption(for: completion),
                                                  tilt: index.isMultiple(of: 2) ? -2 : 1.5, finished: finished)
                                        .frame(width: 168)
                                }
                                .buttonStyle(PressableButtonStyle())
                            }
                        }
                    }
                    .padding(.horizontal, Space.tight).padding(.vertical, Space.beside)
                }
                .scrollIndicators(.hidden)
                .scrollClipDisabled()
            }
        }
    }

    private func caption(for completion: Completion) -> String {
        let step = progress.step(of: completion.challengeID) ?? 0
        return String(localized: "Step \(step)")
    }

    private var campsReached: Int { progress.camps.filter { $0.reached && !$0.isSummit }.count }

    private func statsCard(now: Date) -> some View {
        let next = min(campsReached + 1, 8)
        let away = (campsReached >= 8 ? 60 : next * 7) - progress.completedCount
        let name = model.curriculum?.campName(path: path, number: next) ?? ""
        let day = model.day(for: profile, date: now)
        let recap = day.map { progress.weeklyRecap(endingAt: $0) }
        let personal = day.map { profile.weeklyPersonalActivity(path: path, endingAt: $0) }
        return VStack(alignment: .leading, spacing: Space.beside) {
            // Three across, or stacked at accessibility sizes so labels never break mid-word.
            let layout = dynamicTypeSize.isAccessibilitySize
                ? AnyLayout(VStackLayout(alignment: .leading, spacing: Space.close))
                : AnyLayout(HStackLayout(alignment: .top, spacing: Space.close))
            layout {
                stat("\(progress.completedCount)", of: "/ 60", label: "steps done", id: "steps")
                stat("\(campsReached)", of: "/ 8", label: "camps reached", id: "camps")
                // An empty week says nothing they need to hear.
                if let recap, recap.completedCount > 0 {
                    stat("\(recap.completedCount)", of: nil, label: "steps · last 7 days", id: "week")
                }
            }
            CampBar(done: progress.completedCount, path: path)
            Text(progress.reachedSummit ? String(localized: "Summit reached. Look how far you've come.")
                 : campsReached >= 8 ? (away == 1 ? String(localized: "1 step to the summit")
                                       : String(localized: "\(60 - progress.completedCount) steps to the summit"))
                 : away == 1 ? String(localized: "1 step to Camp \(next) · \(name)")
                 : String(localized: "\(away) steps to Camp \(next) · \(name)"))
                .typography(.caption).foregroundStyle(Palette.inkSecondary)
            let row = model.daysInARow(for: profile, date: now)
            if let days = daysInARowText(row) {
                // Brave moments and their own challenges count as days, but not as steps.
                Text(min(row, 7) > (recap?.completedCount ?? 0) ? String(localized: "\(days), with what you did off the climb") : days).typography(.caption).foregroundStyle(Palette.goldText)
                    .accessibilityIdentifier("growth.days")
            }
            if let recap, recap.gentleCount + recap.privateCount > 0 || recap.ratedCount > 0 || recap.pairedNervesCount > 0 {
                Divider()
                weeklyDetails(recap)
            }
            if let personal, personal.moments + personal.challenges > 0 {
                let activities = [
                    personal.moments == 1 ? String(localized: "1 brave moment logged")
                        : personal.moments > 1 ? String(localized: "\(personal.moments) brave moments logged") : nil,
                    personal.challenges == 1 ? String(localized: "1 own challenge completed")
                        : personal.challenges > 1 ? String(localized: "\(personal.challenges) own challenges completed") : nil
                ].compactMap { $0 }.formatted(.list(type: .and))
                Text("Your own activities · last 7 days: \(activities)")
                    .typography(.caption).foregroundStyle(Palette.inkSecondary)
                    .fixedSize(horizontal: false, vertical: true)
                    .accessibilityIdentifier("growth.recap.personal")
            }
        }
        .padding(Inset.card)
        .frame(maxWidth: .infinity, alignment: .leading)
        .cardSurface()
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("growth.stats")
    }

    /// Counts match the seven-day statistic above, not a lifetime trend or a
    /// psychological score. No additional text when there's nothing to report.
    private func weeklyDetails(_ recap: WeeklyRecap) -> some View {
        VStack(alignment: .leading, spacing: Space.tight) {
            if recap.gentleCount + recap.privateCount > 0 {
                let versions = [
                    recap.standardCount > 0 ? String(localized: "\(recap.standardCount) standard") : nil,
                    recap.gentleCount > 0 ? String(localized: "\(recap.gentleCount) gentle") : nil,
                    recap.privateCount > 0 ? String(localized: "\(recap.privateCount) private") : nil
                ].compactMap { $0 }.formatted(.list(type: .and))
                Text("Versions: \(versions)")
                    .typography(.caption).foregroundStyle(Palette.inkSecondary)
                    .fixedSize(horizontal: false, vertical: true)
                    .accessibilityIdentifier("growth.recap.versions")
            }
            if recap.ratedCount > 0 {
                let ratings = [
                    recap.easyCount > 0 ? String(localized: "\(recap.easyCount) too easy") : nil,
                    recap.rightCount > 0 ? String(localized: "\(recap.rightCount) just right") : nil,
                    recap.hardCount > 0 ? String(localized: "\(recap.hardCount) too hard") : nil
                ].compactMap { $0 }.formatted(.list(type: .and))
                Text("Your ratings: \(ratings)")
                    .typography(.caption).foregroundStyle(Palette.inkSecondary)
                    .fixedSize(horizontal: false, vertical: true)
                    .accessibilityIdentifier("growth.recap.ratings")
            }
            if recap.pairedNervesCount > 0 {
                let comparison = [
                    recap.lessNervousCount > 0 ? String(localized: "\(recap.lessNervousCount) less nervous") : nil,
                    recap.asNervousCount > 0 ? String(localized: "\(recap.asNervousCount) as nervous") : nil,
                    recap.moreNervousCount > 0 ? String(localized: "\(recap.moreNervousCount) more nervous") : nil
                ].compactMap { $0 }.formatted(.list(type: .and))
                Text("Compared with your guesses: \(comparison)")
                    .typography(.caption).foregroundStyle(Palette.inkSecondary)
                    .fixedSize(horizontal: false, vertical: true)
                    .accessibilityIdentifier("growth.recap.nerves")
            }
        }
    }

    private func stat(_ value: String, of total: String?, label: LocalizedStringKey, id: String) -> some View {
        VStack(alignment: .leading, spacing: Space.tight) {
            HStack(alignment: .firstTextBaseline, spacing: Space.tight) {
                Text(value).typography(.title)
                if let total { Text(total).typography(.label).foregroundStyle(Palette.inkSecondary) }
            }
            Text(label).typography(.caption).foregroundStyle(Palette.inkSecondary)
        }
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("growth.stat.\(id)")
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private var latest: ReflectionTarget? {
        progress.completions.last.map { ReflectionTarget(path: path, completion: $0) }
    }

    private var journal: some View {
        VStack(alignment: .leading, spacing: Space.beside) {
            Eyebrow("Journal")
            if let latest {
                Button { sheet = .note(latest) } label: { JournalCard(model: model, profile: profile, target: latest) }
                    .buttonStyle(PressableButtonStyle())
                    .accessibilityIdentifier("growth.latestJournal")
            }
            VStack(spacing: 0) {
                NavigationLink { JournalView(model: model) } label: { row(.write, "All entries") }
                Divider().padding(.leading, Metrics.iconTile + Space.beside)
                NavigationLink { SkillCheckInView(model: model) } label: { row(.haptic, "Skill check-in") }
                if progress.completedCount > 0 {
                    Divider().padding(.leading, Metrics.iconTile + Space.beside)
                    Button { sharing = true } label: { row(.backup, "Show a friend") }
                }
            }
            .padding(.horizontal, Inset.button)
            .cardSurface()
        }
    }

    private func row(_ kind: BrandIcon.Kind, _ title: LocalizedStringKey) -> some View {
        HStack {
            RowLabel(kind: kind, path: path, title: title)
            Spacer()
            Image(systemName: "chevron.right").font(.footnote.weight(.bold)).foregroundStyle(Palette.disabledMark)
                .accessibilityHidden(true)
        }
        .frame(minHeight: Metrics.rowHeight)
        .contentShape(Rectangle())
        .foregroundStyle(Palette.ink)
    }
}

/// The bar under the stats: filled to the steps done, with a tick at each camp.
struct CampBar: View {
    let done: Int
    let path: Path
    var body: some View {
        GeometryReader { geometry in
            let fraction = CGFloat(max(0, min(done, 60))) / 60
            ZStack(alignment: .leading) {
                Capsule().fill(Palette.track)
                if fraction > 0 {
                    Capsule().fill(Palette.fill(for: path))
                        .frame(width: geometry.size.width * fraction)
                }
                ForEach(PathProgress(path: path).camps.filter { !$0.isSummit }) { camp in
                    Capsule().fill(Palette.hairline).frame(width: 2, height: 14)
                        .offset(x: geometry.size.width * CGFloat(camp.lastStep) / 60 - 1)
                }
            }
        }
        .frame(height: 8)
        .accessibilityHidden(true)
    }
}

/// A month, weeks in the user's order; a practised day gets a gold spark, today a ring.
/// Earlier months stay reachable back to the first step, so the sparks never disappear on the 1st.
private struct MonthCalendar: View {
    let model: AppModel
    let profile: Profile
    let now: Date
    /// 0 is this month, −1 the one before.
    @State private var offset = 0
    /// This week by default; the month is one tap away. Large text always lists the month's days.
    @State private var showsMonth = false
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    private var calendar: Calendar {
        var value = Calendar(identifier: .gregorian)
        value.locale = .current
        value.firstWeekday = Calendar.current.firstWeekday
        value.timeZone = TimeZone(identifier: profile.timezoneID) ?? .current
        return value
    }
    private var practised: Set<Int> { Set(profile.progress(for: profile.selectedPath).completions.map(\.dayOrdinal)) }

    /// How many months back the first step was (0 when it was this month).
    private var earliest: Int {
        guard let first = profile.progress(for: profile.selectedPath).completions.first,
              let firstDate = model.date(for: profile, day: first.dayOrdinal) else { return 0 }
        guard let firstMonth = calendar.dateInterval(of: .month, for: firstDate),
              let currentMonth = calendar.dateInterval(of: .month, for: now) else { return 0 }
        let months = calendar.dateComponents([.month], from: firstMonth.start, to: currentMonth.start).month ?? 0
        return -max(0, months)
    }

    private var monthOffset: Int { max(earliest, min(0, offset)) }

    private func date(for day: Int, month: Date) -> Date? {
        let components = calendar.dateComponents([.year, .month], from: month)
        guard let value = calendar.date(from: DateComponents(year: components.year, month: components.month, day: day, hour: 12)),
              calendar.component(.day, from: value) == day,
              calendar.component(.month, from: value) == components.month else { return nil }
        return value
    }

    /// The seven days of the current week, which can start in the month before.
    private var thisWeek: [MonthDay] {
        guard let start = calendar.dateInterval(of: .weekOfYear, for: now)?.start else { return [] }
        return (0..<7).compactMap { index in
            guard let day = calendar.date(byAdding: .day, value: index, to: start),
                  let date = calendar.date(bySettingHour: 12, minute: 0, second: 0, of: day) else { return nil }
            let done = model.day(for: profile, date: date).map { practised.contains($0) } ?? false
            return MonthDay(day: calendar.component(.day, from: date), date: date, isToday: calendar.isDate(date, inSameDayAs: now),
                            isFuture: date > now && !calendar.isDate(date, inSameDayAs: now), done: done)
        }
    }

    private func homeStyle(_ format: Date.FormatStyle) -> Date.FormatStyle {
        var style = format
        style.calendar = calendar
        style.timeZone = calendar.timeZone
        return style
    }

    var body: some View {
        let shown = calendar.date(byAdding: .month, value: monthOffset, to: now) ?? now
        let month = calendar.dateInterval(of: .month, for: shown)!
        let days = calendar.range(of: .day, in: .month, for: shown)!.count
        let lead = (calendar.component(.weekday, from: month.start) - calendar.firstWeekday + 7) % 7
        let symbols = calendar.veryShortStandaloneWeekdaySymbols
        let names = calendar.standaloneWeekdaySymbols
        let ordered = (0..<7).map { (calendar.firstWeekday - 1 + $0) % 7 }
        // In an earlier month every day is past, and none is today.
        let today = monthOffset == 0 ? calendar.component(.day, from: now) : days + 1
        let sameYear = calendar.component(.year, from: shown) == calendar.component(.year, from: now)
        let title = shown.formatted(homeStyle(sameYear ? .dateTime.month(.wide) : .dateTime.month(.wide).year()))
        let weekOnly = !showsMonth && !dynamicTypeSize.isAccessibilitySize
        let records: [MonthDay] = weekOnly ? thisWeek : (1...days).compactMap { day -> MonthDay? in
            guard let date = date(for: day, month: shown) else { return nil }
            let done = model.day(for: profile, date: date).map { practised.contains($0) } ?? false
            return MonthDay(day: day, date: date, isToday: day == today, isFuture: day > today, done: done)
        }
        let sparks = records.filter(\.done).count
        let caption = sparks == 1 ? String(localized: "1 practised day")
            : String(localized: "\(sparks) practised days")
        let columns = Array(repeating: GridItem(.flexible(), spacing: Space.tight), count: 7)
        VStack(alignment: .leading, spacing: Space.beside) {
            let headerLayout = dynamicTypeSize.isAccessibilitySize
                ? AnyLayout(VStackLayout(alignment: .leading, spacing: Space.tight))
                : AnyLayout(HStackLayout(alignment: .center, spacing: Space.beside))
            headerLayout {
                VStack(alignment: .leading, spacing: Space.tight) {
                    Text(weekOnly ? String(localized: "This week") : title).typography(.cardTitle)
                        .fixedSize(horizontal: false, vertical: true)
                        .accessibilityAddTraits(.isHeader)
                        .accessibilityIdentifier("growth.calendar.title")
                    if sparks > 0 {
                        Text(caption).typography(.caption).foregroundStyle(Palette.inkSecondary)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                if earliest < 0 && !weekOnly {
                    HStack(spacing: Space.tight) {
                        monthButton("chevron.left", label: "Previous month", enabled: monthOffset > earliest) { offset = monthOffset - 1 }
                        monthButton("chevron.right", label: "Next month", enabled: monthOffset < 0) { offset = monthOffset + 1 }
                    }
                }
            }
            if dynamicTypeSize.isAccessibilitySize {
                // The grid is read-only; only practised dates and today carry
                // information. Give them full-width rows instead of capping type.
                accessibleMonth(records)
            } else {
                LazyVGrid(columns: columns, spacing: Space.tight) {
                    // Each cell needs its own identity: header, blanks and days share one grid.
                    ForEach(ordered.map { 1000 + $0 }, id: \.self) { index in
                        Text(symbols[index - 1000]).typography(.caption).foregroundStyle(Palette.inkSecondary)
                            .accessibilityLabel(Text(names[index - 1000]))
                    }
                    if weekOnly {
                        ForEach(records) { cell($0) }
                    } else {
                        ForEach((0..<lead).map { -100 - $0 }, id: \.self) { _ in
                            Color.clear.frame(height: Metrics.minTapTarget).accessibilityHidden(true)
                        }
                        ForEach(1...days, id: \.self) { day in
                            if let record = records.first(where: { $0.day == day }) {
                                cell(record)
                            } else {
                                Color.clear.frame(height: Metrics.minTapTarget).accessibilityHidden(true)
                            }
                        }
                    }
                }
                .accessibilityElement(children: .contain)
                .accessibilityIdentifier("growth.calendar.grid")
                Button {
                    offset = 0
                    withAnimation(Motion.change(reduceMotion)) { showsMonth.toggle() }
                } label: {
                    // The whole row takes the tap, not only the words.
                    Text(showsMonth ? "Show this week" : "Show the month")
                        .typography(.label).foregroundStyle(Palette.accent(for: profile.selectedPath))
                        .frame(maxWidth: .infinity, minHeight: Metrics.minTapTarget)
                        .contentShape(Rectangle())
                }
            }
        }
        .padding(Inset.card)
        .frame(maxWidth: .infinity, alignment: .leading)
        .cardSurface()
        .onChange(of: profile.selectedPath) { _, _ in offset = 0 }
        .onChange(of: earliest) { _, _ in offset = monthOffset }
    }

    private func monthButton(_ symbol: String, label: LocalizedStringKey, enabled: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: symbol).font(.footnote.weight(.heavy))
                .foregroundStyle(enabled ? Palette.accent(for: profile.selectedPath) : Palette.disabledMark)
                .frame(width: Metrics.minTapTarget, height: Metrics.minTapTarget)
                .background(Palette.track(for: profile.selectedPath).opacity(enabled ? 1 : 0.5), in: Circle().inset(by: 4))
        }
        .disabled(!enabled)
        .accessibilityLabel(label)
    }

    private struct MonthDay: Identifiable {
        let day: Int
        let date: Date
        let isToday: Bool
        let isFuture: Bool
        let done: Bool
        var id: Int { day }
        var status: LocalizedStringKey {
            if isToday { return done ? "Today, practised" : "Today" }
            if done { return "Practised" }
            if isFuture { return "Upcoming" }
            return ""
        }
    }

    private func accessibleMonth(_ records: [MonthDay]) -> some View {
        let meaningful = records.filter { $0.done || $0.isToday }
        return VStack(alignment: .leading, spacing: Space.beside) {
            if meaningful.isEmpty {
                Text("No practised dates in this month.")
                    .typography(.body).foregroundStyle(Palette.inkSecondary)
                    .fixedSize(horizontal: false, vertical: true)
            } else {
                ForEach(meaningful) { record in
                    HStack(alignment: .top, spacing: Space.close) {
                        if record.done {
                            SparkleShape().fill(Palette.gold)
                                .frame(width: Metrics.recordMark, height: Metrics.recordMark)
                                .accessibilityHidden(true)
                        }
                        VStack(alignment: .leading, spacing: Space.tight) {
                            Text(record.date, format: homeStyle(.dateTime.weekday(.wide).month(.wide).day()))
                                .typography(.body).fixedSize(horizontal: false, vertical: true)
                            Text(record.status).typography(.caption).foregroundStyle(Palette.inkSecondary)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                    }
                    .accessibilityElement(children: .combine)
                    .accessibilityIdentifier("growth.calendar.day.\(record.day)")
                }
            }
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("growth.calendar.list")
    }

    private func cell(_ record: MonthDay) -> some View {
        VStack(spacing: 0) {
            Text("\(record.day)").typography(.caption)
                .fontWeight(record.isToday || record.done ? .heavy : .semibold)
                .foregroundStyle(record.isToday ? Palette.accent(for: profile.selectedPath) : Palette.inkSecondary)
                .accessibilityLabel(Text(record.date, format: homeStyle(.dateTime.weekday(.wide).month(.wide).day())))
                .accessibilityValue(Text(record.status))
                .accessibilityIdentifier("growth.calendar.day.\(record.day)")
            if record.done {
                SparkleShape().fill(Palette.gold).frame(width: 9, height: 9)
                    .accessibilityHidden(true)
            }
        }
        .frame(maxWidth: .infinity, minHeight: Metrics.minTapTarget)
        .contentShape(Rectangle())
        .background {
            if record.isToday || record.done {
                RoundedRectangle(cornerRadius: Metrics.optionRadius)
                    .fill(Palette.tint(for: profile.selectedPath))
                    .overlay {
                        if record.isToday {
                            RoundedRectangle(cornerRadius: Metrics.optionRadius)
                                .strokeBorder(Palette.fill(for: profile.selectedPath), lineWidth: Stroke.selected)
                        }
                    }
            }
        }
    }
}

/// The latest step with its rating and note, as on mockup 5.
private struct JournalCard: View {
    let model: AppModel
    let profile: Profile
    let target: ReflectionTarget
    /// Only the newest entry asks for a note in the path colour; the rest offer it quietly.
    var invitesNote = true
    private var title: String {
        model.curriculum?.exercise(path: target.path, id: target.completion.challengeID)?.title ?? ""
    }
    private var step: Int {
        profile.progress(for: target.path).step(of: target.completion.challengeID) ?? 0
    }
    private var when: String {
        let today = model.day(for: profile)
        return today == target.completion.dayOrdinal ? String(localized: "Today · Step \(step)") : String(localized: "Step \(step)")
    }
    var body: some View {
        VStack(alignment: .leading, spacing: Space.close) {
            HStack {
                Text(when).typography(.caption).textCase(.uppercase).foregroundStyle(Palette.goldText)
                Spacer()
                if let rating = target.completion.rating {
                    Text(rating == .easy ? "Too easy" : rating == .right ? "Just right" : "Too hard")
                        .typography(.caption)
                        .foregroundStyle(Palette.accent(for: target.path))
                        .padding(.horizontal, Space.close).padding(.vertical, Space.tight)
                        .background(Palette.tint(for: target.path), in: RoundedRectangle(cornerRadius: Metrics.labelRadius))
                }
            }
            Text(title).typography(.label)
            Text(target.completion.reflection.map { "\u{201C}\($0)\u{201D}" } ?? (invitesNote ? String(localized: "Add a note about how it went") : String(localized: "Add a note")))
                .typography(.label).fontWeight(.semibold).italic(target.completion.reflection != nil)
                .foregroundStyle(target.completion.reflection == nil && invitesNote ? Palette.accent(for: target.path) : Palette.inkSecondary)
                .lineLimit(3)
                .multilineTextAlignment(.leading)
            // The photo kept when the step was finished, framed like a print.
            SavedPhotoPreview(model: model, path: target.path, challengeID: target.completion.challengeID, pixels: 640) { photo, finished in
                PolaroidPhoto(image: photo, caption: "", tilt: -1.5, finished: finished)
                    .frame(maxWidth: 190)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, Space.close)
            }
        }
        .padding(Inset.card)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Palette.journal, in: RoundedRectangle(cornerRadius: Metrics.cardRadius))
        .overlay(RoundedRectangle(cornerRadius: Metrics.cardRadius).strokeBorder(Palette.journalLine, lineWidth: Stroke.outline))
        .foregroundStyle(Palette.ink)
    }
}

/// Journal as in mockup 19: filter chips, entries grouped by camp as cards, and optional
/// "worth another try" revisits for steps rated too hard. Revisiting never changes progress.
struct JournalView: View {
    let model: AppModel
    private var profile: Profile? {
        if case .ready(let profile) = model.launch { return profile }
        return nil
    }
    private enum Filter: CaseIterable { case all, notes, hard, right, easy }
    @State private var filter: Filter = .all
    @State private var reflection: ReflectionTarget?

    private struct Group: Identifiable {
        let id: String
        let title: String
        let entries: [ReflectionTarget]
    }

    private func step(_ target: ReflectionTarget) -> Int {
        profile?.progress(for: target.path).step(of: target.completion.challengeID) ?? 0
    }

    private var groups: [Group] {
        guard let profile else { return [] }
        var all: [ReflectionTarget] = []
        for path in Path.allCases {
            for completion in profile.progress(for: path).completions {
                let keep: Bool = switch filter {
                case .all: true
                case .notes: completion.reflection != nil || completion.mood != nil
                case .hard: completion.rating == .hard
                case .right: completion.rating == .right
                case .easy: completion.rating == .easy
                }
                if keep { all.append(ReflectionTarget(path: path, completion: completion)) }
            }
        }
        let manyPaths = Set(all.map(\.path)).count > 1
        let grouped = Dictionary(grouping: all) { "\($0.path.rawValue)-\((step($0) - 1) / 7 + 1)" }
        return grouped.map { key, entries in
            let first = entries[0]
            let camp = (step(first) - 1) / 7 + 1
            let name = model.curriculum?.campName(path: first.path, number: camp) ?? ""
            // Eight camps; steps 57–60 are the last stretch, not a ninth camp.
            let stretch = camp > 8 ? String(localized: "To the summit") : String(localized: "Camp \(camp) · \(name)")
            let title = (manyPaths ? first.path.title + " · " : "") + stretch
            return Group(id: key, title: title, entries: entries.sorted { $0.completion.dayOrdinal > $1.completion.dayOrdinal })
        }
        .sorted { ($0.entries.first?.completion.dayOrdinal ?? 0) > ($1.entries.first?.completion.dayOrdinal ?? 0) }
    }

    var body: some View {
        let visible = groups
        ScrollView {
            LazyVStack(alignment: .leading, spacing: Space.peer) {
                // In the page, not the navigation bar: the bar clips the hook of the "J".
                ScreenTitle("Journal", subtitle: String(localized: "Your steps and reflections · private"))
                // Filters help once there's something to look through.
                if filter != .all || visible.reduce(0, { $0 + $1.entries.count }) > 4 {
                ScrollView(.horizontal) {
                    HStack(spacing: Space.close) {
                        ForEach(Filter.allCases, id: \.self) { item in
                            Button { filter = item } label: {
                                Text(label(item)).typography(.label)
                                    .padding(.horizontal, Inset.chip).frame(minHeight: Metrics.minTapTarget)
                                    .chipSurface(filter == item, path: profile?.selectedPath ?? .social)
                            }
                            .buttonStyle(PressableButtonStyle())
                            .accessibilityAddTraits(filter == item ? .isSelected : [])
                        }
                    }
                }
                .scrollIndicators(.hidden)
                .contentMargins(.horizontal, Inset.page, for: .scrollContent)
                .padding(.horizontal, -Inset.page)
                }
                if visible.isEmpty {
                    Text("No entries here yet. Completed steps appear in the journal; notes are always optional.")
                        .typography(.body).foregroundStyle(Palette.inkSecondary)
                        .padding(.top, Space.close)
                }
                ForEach(visible) { group in
                    VStack(alignment: .leading, spacing: Space.beside) {
                        Eyebrow(LocalizedStringKey(group.title))
                        VStack(alignment: .leading, spacing: Space.peer) {
                            ForEach(group.entries) { entry in
                                Button { reflection = entry } label: {
                                    if let profile { JournalCard(model: model, profile: profile, target: entry, invitesNote: entry.id == visible.first?.entries.first?.id) }
                                }
                                .buttonStyle(PressableButtonStyle())
                            }
                        }
                    }
                    .padding(.top, Space.beside)
                }
            }
            .padding(.horizontal, Inset.page)
            .padding(.bottom, Space.section)
        }
        .navigationTitle("Journal")
        .navigationBarTitleDisplayMode(.inline)
        .brandPage()
        .toolbar {
            ToolbarItem(placement: .principal) { Color.clear.frame(width: 1, height: 1).accessibilityHidden(true) }
            if !exportText.isEmpty {
                ToolbarItem(placement: .topBarTrailing) {
                    // Readable text, not the JSON backup: for keeping or sharing your notes.
                    // It goes through the share sheet, so nothing leaves unless you send it.
                    ShareLink(item: JournalExport(text: exportText), preview: SharePreview(String(localized: "My BoldShift journal"))) {
                        Image(systemName: "square.and.arrow.up")
                    }
                    .accessibilityLabel("Export journal as text")
                }
            }
        }
        .sheet(item: $reflection) { target in ReflectionEditor(model: model, target: target).holdClimbRoute(model) }
    }

    /// Every finished step with its version, rating, mood and note, as Markdown-style text.
    private var exportText: String {
        guard let profile, let curriculum = model.curriculum else { return "" }
        var lines: [String] = []
        for path in Path.allCases {
            let completions = profile.progress(for: path).completions
            guard !completions.isEmpty else { continue }
            let ordered = curriculum.resolvedOrder(profile: profile, path: path)
            lines += ["## \(path.title)", ""]
            for completion in completions {
                let index = ordered.firstIndex { $0.id == completion.challengeID }
                let title = index.map { ordered[$0].title } ?? ""
                var facts = [model.formattedDate(for: profile, day: completion.dayOrdinal) ?? "",
                             String(localized: "\(completion.variant.title) version")]
                switch completion.rating {
                case .easy: facts.append(String(localized: "Too easy"))
                case .right: facts.append(String(localized: "Just right"))
                case .hard: facts.append(String(localized: "Too hard"))
                case nil: break
                }
                if let mood = completion.mood { facts.append(mood.title) }
                lines.append("### " + String(localized: "Step \((index ?? 0) + 1) · \(title)"))
                lines.append(facts.filter { !$0.isEmpty }.joined(separator: " · "))
                if let guess = completion.expected, let felt = completion.felt {
                    lines.append(String(localized: "Your guess: \(guess.long). Really: \(felt.long)."))
                }
                if let note = completion.reflection { lines += ["", note] }
                lines.append("")
            }
        }
        if !profile.braveMoments.isEmpty {
            lines += ["## " + String(localized: "Brave moments"), ""]
            for moment in profile.braveMoments {
                lines.append("- " + [model.formattedDate(for: profile, day: moment.day) ?? "", moment.title]
                    .filter { !$0.isEmpty }.joined(separator: " · "))
            }
            lines.append("")
        }
        let own = profile.personalPractices.filter { !$0.isOpen }
        if !own.isEmpty {
            lines += ["## " + String(localized: "Your own challenges"), ""]
            for item in own {
                let day = item.completedDay.flatMap { model.formattedDate(for: profile, day: $0) } ?? ""
                lines.append("- " + [day, item.fullTitle].filter { !$0.isEmpty }.joined(separator: " · "))
                if let guess = item.expected, let felt = item.felt {
                    lines.append("  " + String(localized: "Your guess: \(guess.long). Really: \(felt.long)."))
                }
            }
            lines.append("")
        }
        guard !lines.isEmpty else { return "" }
        return (["# " + String(localized: "My BoldShift journal"),
                 String(localized: "Private notes, exported \(Date.now.formatted(date: .long, time: .omitted))."), ""] + lines)
            .joined(separator: "\n")
    }

    private func label(_ filter: Filter) -> LocalizedStringKey {
        switch filter {
        case .all: "All"
        case .notes: "Notes"
        case .hard: "Too hard"
        case .right: "Just right"
        case .easy: "Too easy"
        }
    }
}

struct ReflectionEditor: View {
    let model: AppModel
    let target: ReflectionTarget
    @Environment(\.dismiss) private var dismiss
    @Environment(ToastCenter.self) private var toasts
    @State private var note: String
    @State private var mood: ReflectionMood?
    @State private var saving = false
    @State private var discarding = false
    @State private var canDictate = false
    private var unsaved: KeptPlace.WordsKey { .note(target.path, target.completion.challengeID) }
    private var hasChanges: Bool { note != (target.completion.reflection ?? "") || mood != target.completion.mood }
    init(model: AppModel, target: ReflectionTarget) {
        self.model = model
        self.target = target
        _note = State(initialValue: model.place.words(for: .note(target.path, target.completion.challengeID)) ?? target.completion.reflection ?? "")
        _mood = State(initialValue: target.completion.mood)
    }
    var body: some View {
        NavigationStack {
            Form {
                Group {
                    Section("How did it feel? (optional)") {
                        Picker("Mood", selection: $mood) {
                            Text("Not specified").tag(nil as ReflectionMood?)
                            ForEach(ReflectionMood.allCases, id: \.self) { value in
                                Text(value.title).tag(Optional(value))
                            }
                        }
                    }
                    Section("What did you notice?") {
                        TextEditor(text: $note)
                            .frame(minHeight: Metrics.primaryHeight * 3)
                            .accessibilityLabel("Private reflection")
                            .accessibilityIdentifier("reflection.note")
                        if canDictate {
                            DictationButton(path: target.path) { words in
                                note = note.isEmpty ? words : note + (note.hasSuffix(" ") ? "" : " ") + words
                            }
                            .padding(.vertical, Space.tight)
                        }
                        Text("Optional. Saved on this device. Leave blank to remove the reflection.")
                            .typography(.caption)
                    }
                }
                .listRowBackground(Palette.card)
            }
            .disabled(saving)
            .task { canDictate = await Dictation.checkAvailable() }
            .navigationTitle("Reflection")
            .brandPage()
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { if hasChanges { discarding = true } else { dismiss() } }.disabled(saving)
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save") {
                        saving = true
                        Task {
                            let saved = await model.reflect(path: target.path, id: target.completion.challengeID, note: note, mood: mood)
                            saving = false
                            if saved {
                                model.place.forget(unsaved)
                                toasts.show(String(localized: "Note saved"))
                                dismiss()
                            }
                        }
                    }
                    .disabled(saving || note.utf8.count > 16_384)
                }
            }
            .onChange(of: note) { _, new in model.place.keep(new, for: unsaved, saved: target.completion.reflection ?? "") }
            .interactiveDismissDisabled(saving || hasChanges)
            .alert("Discard unsaved changes?", isPresented: $discarding) {
                Button("Discard", role: .destructive) { model.place.forget(unsaved); dismiss() }
                Button("Keep editing", role: .cancel) {}
            }
        }
    }
}

private extension SkillEase {
    var title: String {
        switch self {
        case .difficult: String(localized: "Difficult right now")
        case .manageable: String(localized: "Manageable")
        case .comfortable: String(localized: "Comfortable")
        }
    }
}

private struct SkillCheckInView: View {
    let model: AppModel
    @State private var ease: SkillEase?
    @State private var deleting: SkillCheckIn?
    @State private var confirming = false
    private var profile: Profile? {
        if case .ready(let profile) = model.launch { return profile }
        return nil
    }

    var body: some View {
        List {
            Group {
                if let profile {
                    Section(profile.selectedPath.title) {
                        Text("How does practising this skill feel right now?")
                        Picker("Your experience", selection: $ease) {
                            Text("Choose if you want").tag(nil as SkillEase?)
                            ForEach(SkillEase.allCases, id: \.self) { item in
                                Text(item.title).tag(Optional(item))
                            }
                        }
                        Button("Save check-in") {
                            guard let selected = ease else { return }
                            Task {
                                if await model.recordSkillCheckIn(path: profile.selectedPath, ease: selected) {
                                    ease = nil
                                }
                            }
                        }
                        .disabled(ease == nil || model.busy || !canRecord(profile))
                        .frame(minHeight: Metrics.minTapTarget)
                        Text(canRecord(profile) ? "You can edit today's answer or return after seven days. No right or wrong answer."
                             : "You can record another check-in seven days after the last one.")
                            .typography(.caption)
                    }
                    Section("Your previous answers") {
                        let records = profile.skillCheckIns.filter { $0.path == profile.selectedPath }.sorted { $0.day > $1.day }
                        if records.isEmpty {
                            Text("No check-ins yet.").foregroundStyle(Palette.inkSecondary)
                        }
                        ForEach(records) { item in
                            HStack {
                                VStack(alignment: .leading, spacing: Space.tight) {
                                    Text(item.ease.title)
                                    Text(dayTitle(item.day)).typography(.caption)
                                }
                                Spacer()
                                Button(role: .destructive) {
                                    deleting = item
                                    confirming = true
                                } label: {
                                    Image(systemName: "trash")
                                        .frame(minWidth: Metrics.minTapTarget, minHeight: Metrics.minTapTarget)
                                        .accessibilityLabel("Remove check-in")
                                }
                                .buttonStyle(.borderless)
                                .disabled(model.busy)
                            }
                        }
                    }
                }
            }
            .listRowBackground(Palette.card)
        }
        .navigationTitle("Skill check-in")
        .brandPage()
        .alert("Remove this check-in?", isPresented: $confirming) {
            Button("Remove", role: .destructive) {
                if let id = deleting?.id {
                    Task { await model.removeSkillCheckIn(id: id) }
                }
                deleting = nil
            }
            Button("Cancel", role: .cancel) { deleting = nil }
        }
    }

    private func canRecord(_ profile: Profile) -> Bool {
        guard let day = model.day(for: profile) else { return false }
        guard let last = profile.skillCheckIns.filter({ $0.path == profile.selectedPath }).map(\.day).max() else { return true }
        return day == last || day - last >= 7
    }

    private func dayTitle(_ day: Int) -> String {
        let formatter = DateFormatter()
        formatter.calendar = Calendar(identifier: .gregorian)
        formatter.timeZone = .gmt
        formatter.dateStyle = .medium
        return formatter.string(from: Date(timeIntervalSince1970: Double(day) * 86_400))
    }
}

/// Visible rows decode on a dedicated actor. Reserve the same geometry while
/// loading; cancellation or a restore invalidates the result before display.
struct SavedPhotoPreview<Content: View>: View {
    let model: AppModel
    let path: Path
    let challengeID: Int
    let pixels: Int
    @ViewBuilder let content: (UIImage?, Bool) -> Content
    @State private var loadedKey: PhotoPreviewKey?
    @State private var image: UIImage?

    var body: some View {
        if let key = model.photoKey(path: path, id: challengeID, pixels: pixels) {
            content(loadedKey == key ? image : nil, loadedKey == key)
                .task(id: key) {
                    let decoded = await model.photo(for: key, path: path, challengeID: challengeID)
                    guard !Task.isCancelled, key == model.photoKey(path: path, id: challengeID, pixels: pixels) else { return }
                    image = decoded
                    loadedKey = key
                }
        }
    }
}

struct PhotoPreviewPlaceholder: View {
    let finished: Bool
    var body: some View {
        ZStack {
            Palette.cardMuted
            if finished {
                Image(systemName: "photo").foregroundStyle(Palette.inkSecondary)
                    .accessibilityLabel("Photo unavailable")
            } else {
                ProgressView().accessibilityLabel("Preparing photo")
            }
        }
    }
}

/// A photo framed like an instant print: a white border, a wider foot with a caption, and a
/// slight tilt, so a step's proof feels like a keepsake rather than a thumbnail.
struct PolaroidPhoto: View {
    let image: UIImage?
    let caption: String
    var tilt: Double = 0
    var finished = true

    var body: some View {
        VStack(spacing: Space.close) {
            Color.clear
                .aspectRatio(1, contentMode: .fit)
                .overlay {
                    if let image { Image(uiImage: image).resizable().scaledToFill() }
                    else { PhotoPreviewPlaceholder(finished: finished) }
                }
                .clipped()
            // A blank foot when there is no caption, as on a real print.
            Text(caption.isEmpty ? " " : caption).typography(.caption).foregroundStyle(Palette.inkSecondary)
                .lineLimit(1)
                .frame(maxWidth: .infinity, alignment: .leading)
        }
        .padding([.top, .horizontal], Space.close)
        .padding(.bottom, Space.beside)
        .background(Palette.card)
        .elevation(.raised)
        .rotationEffect(.degrees(tilt))
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(image == nil ? (finished ? Text("Photo unavailable") : Text("Preparing photo")) :
                            (caption.isEmpty ? Text("Your photo from this step") : Text("Your photo · \(caption)")))
    }
}


/// Preparation is independent of journey completion and purchases. No answers,
/// scenario selections or private rehearsal history are written to disk.
/// The journey remains complete. Extra exercises are private rehearsals, not new awards.
private extension SkillPractice {
    var times: String { count == 1 ? String(localized: "Once") : String(localized: "\(count) times") }
}

/// A skill and one fact about it; the fact goes underneath when there's no room beside it.
private struct SkillLine: View {
    let name: String
    let detail: String
    var body: some View {
        ViewThatFits(in: .horizontal) {
            HStack(alignment: .firstTextBaseline, spacing: Space.beside) { title; Spacer(minLength: 0); fact }
            VStack(alignment: .leading, spacing: Space.tight) { title; fact }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .combine)
    }
    private var title: some View { Text(name).typography(.label) }
    private var fact: some View { Text(detail).typography(.caption).foregroundStyle(Palette.inkSecondary) }
}

/// Every skill they've practised, since the first step.
private struct SkillsView: View {
    let model: AppModel
    let profile: Profile
    let skills: [SkillPractice]
    var body: some View {
        List {
            Section {
                ForEach(skills, id: \.skill) { item in
                    SkillLine(name: item.skill.title, detail: [item.times,
                                                               model.formattedDate(for: profile, day: item.lastDay)].compactMap(\.self).joined(separator: " · "))
                        .frame(minHeight: Metrics.minTapTarget)
                }
            } footer: {
                Text("How many finished steps practised each one, and the last time.")
                    .typography(.caption).foregroundStyle(Palette.inkSecondary)
            }
            .listRowBackground(Palette.card)
        }
        .navigationTitle("Skills you've practised")
        .brandPage()
    }
}

/// A lightweight reference library, not a queue. All earned choices remain available.
private struct LessonReviewLibrary: View {
    let lessons: [EarnedLesson]
    let suggested: EarnedLesson?

    var body: some View {
        List {
            if let suggested {
                Section("Worth another look") {
                    row(suggested)
                }
                .listRowBackground(Palette.card)
            }
            let remaining = lessons.filter { $0.id != suggested?.id }
            if !remaining.isEmpty {
                Section("From your lessons") {
                    ForEach(remaining) { item in row(item) }
                }
                .listRowBackground(Palette.card)
            }
        }
        .navigationTitle("Your lesson ideas")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar(.visible, for: .navigationBar)
        .brandPage()
    }

    private func row(_ item: EarnedLesson) -> some View {
        NavigationLink {
            LessonReviewView(item: item)
        } label: {
            VStack(alignment: .leading, spacing: Space.tight) {
                Text(item.lesson.idea).typography(.label).foregroundStyle(Palette.ink)
                Text("\(item.path.title) · Step \(item.step)").typography(.caption)
                    .foregroundStyle(Palette.inkSecondary)
            }
            .fixedSize(horizontal: false, vertical: true)
            .frame(minHeight: Metrics.minTapTarget, alignment: .leading)
        }
        .accessibilityIdentifier("practice.lessonIdea.\(item.id)")
    }
}

private struct LessonReviewView: View {
    let item: EarnedLesson
    @State private var revealed = false

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: Space.peer) {
                ScreenTitle(LocalizedStringKey(item.lesson.idea), subtitle: item.title)
                VStack(alignment: .leading, spacing: Space.beside) {
                    Text(item.lesson.more).typography(.body)
                    Text(item.lesson.prompt).typography(.cardTitle)
                    Text("Take a moment to think of what you might choose today.")
                        .typography(.body).foregroundStyle(Palette.inkSecondary)
                    DisclosureGroup(isExpanded: $revealed) {
                        VStack(alignment: .leading, spacing: Space.beside) {
                            Eyebrow("Your choice last time")
                            Text(item.choice.text).typography(.title)
                            Text(item.lesson.why).typography(.cardTitle)
                            Text(item.lesson.because).typography(.body).foregroundStyle(Palette.inkSecondary)
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(.top, Space.close)
                    } label: {
                        Text("See my earlier choice").typography(.label)
                            .frame(minHeight: Metrics.minTapTarget, alignment: .leading)
                    }
                    .tint(Palette.accent(for: item.path))
                    .accessibilityIdentifier("practice.lessonIdea.reveal")
                }
                .fixedSize(horizontal: false, vertical: true)
                .padding(Inset.card)
                .frame(maxWidth: .infinity, alignment: .leading)
                .cardSurface()
                Text("You can choose differently next time. There is no score or saved review.")
                    .typography(.caption).foregroundStyle(Palette.inkSecondary)
            }
            .padding(.horizontal, Inset.page)
            .padding(.bottom, Space.section)
        }
        .foregroundStyle(Palette.ink)
        .background(Palette.ground.ignoresSafeArea())
        .navigationTitle("Revisit an idea")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar(.visible, for: .navigationBar)
    }
}

private struct ExtraPracticeView: View {
    let profile: Profile
    let curriculum: Curriculum
    @State private var search = ""

    var body: some View {
        let path = profile.selectedPath
        let exercises = RehearsalLibrary.summitLibrary(path: path, profile: profile, curriculum: curriculum)
        let query = search.trimmingCharacters(in: .whitespacesAndNewlines)
        let matching = exercises.filter { item in
            query.isEmpty || item.exercise.title.localizedStandardContains(query)
                || item.exercise.skill?.title.localizedStandardContains(query) == true
        }
        let groups = Dictionary(grouping: matching, by: \.exercise.skill)
        List {
            Group {
                if query.isEmpty && !exercises.isEmpty {
                    Section {
                        Text("Your summit stays yours. These \(exercises.count) exercises are available for private practice without changing your progress.")
                            .typography(.body)
                    }
                }
                ForEach(Skill.allCases.filter { groups[$0] != nil }, id: \.self) { skill in
                    Section(skill.title) {
                        exerciseRows(groups[skill] ?? [], path: path)
                    }
                }
                if let other = groups[nil] {
                    Section("Other private practice") { exerciseRows(other, path: path) }
                }
            }
            .listRowBackground(Palette.card)
        }
        .overlay {
            if matching.isEmpty {
                if query.isEmpty {
                    ContentUnavailableView("No extra exercises available", systemImage: "book.closed")
                } else {
                    ContentUnavailableView.search(text: query)
                }
            }
        }
        .searchable(text: $search, placement: .navigationBarDrawer(displayMode: .always), prompt: "Search exercises or skills")
        .navigationTitle("More to explore")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar(.visible, for: .navigationBar)
        .brandPage()
    }

    @ViewBuilder private func exerciseRows(_ exercises: [SummitPractice], path: Path) -> some View {
        ForEach(exercises) { item in
            RehearsalLink(style: PressableButtonStyle()) {
                RehearsalView(situation: item.script.situation, path: path, script: item.script,
                              backTitle: "Back to exercises")
            } label: {
                Text(item.exercise.title).typography(.label).foregroundStyle(Palette.ink)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .contentShape(Rectangle())
            }
            .frame(minHeight: Metrics.minTapTarget)
            .accessibilityIdentifier("practice.extra.\(item.id)")
        }
    }
}

/// Earned program history stays readable even when Pro ends.
private struct PreparedView: View {
    let model: AppModel
    let profile: Profile
    let plans: [RepeatPlan]
    let today: Int

    var body: some View {
        List {
            ForEach(plans.reversed()) { plan in
                NavigationLink {
                    PreparedDetailView(model: model, profile: profile, plan: plan)
                } label: {
                    VStack(alignment: .leading, spacing: Space.tight) {
                        Text(plan.situation.title).typography(.label)
                        Text("\(plan.doneDays.count) of \(plan.stepIDs.count) practices · \(status(plan))")
                            .typography(.caption).foregroundStyle(Palette.inkSecondary)
                        if let date = model.formattedDate(for: profile, day: plan.createdDay) {
                            Text(date).typography(.caption).foregroundStyle(Palette.inkSecondary)
                        }
                    }
                    .fixedSize(horizontal: false, vertical: true)
                    .frame(minHeight: Metrics.minTapTarget, alignment: .leading)
                    .accessibilityElement(children: .combine)
                }
                .accessibilityIdentifier("preparation.history.plan.\(plan.id.uuidString)")
                .listRowBackground(Palette.card)
            }
        }
        .navigationTitle("What you've prepared for")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar(.visible, for: .navigationBar)
        .brandPage()
    }

    private func status(_ plan: RepeatPlan) -> String {
        if plan.stepsLeft == 0 { return String(localized: "Complete") }
        if plan.stoppedDay != nil { return String(localized: "Stopped") }
        if let deadline = plan.eventDay, deadline < today { return String(localized: "Ended") }
        return plan.isOpen(today: today) ? String(localized: "In progress") : String(localized: "Saved")
    }
}

/// The completed exercise titles, skills and dates, derived from the saved run.
/// Planned days and unsaved rehearsal answers do not appear here.
private struct PreparedDetailView: View {
    let model: AppModel
    let profile: Profile
    let plan: RepeatPlan

    var body: some View {
        let records = model.curriculum?.completedPractices(of: plan) ?? []
        List {
            Section {
                if records.isEmpty {
                    Text(plan.doneDays.isEmpty ? "No completed practices yet."
                         : "The saved exercise details aren't available. Your completed practice count is kept.")
                        .typography(.body)
                        .foregroundStyle(Palette.inkSecondary)
                } else {
                    ForEach(records) { item in
                        VStack(alignment: .leading, spacing: Space.tight) {
                            Text("Practice \(item.number)").typography(.caption).foregroundStyle(Palette.inkSecondary)
                            Text(item.title).typography(.label)
                            if let skill = item.skill { Text(skill.title).typography(.caption).foregroundStyle(Palette.inkSecondary) }
                            if let date = model.formattedDate(for: profile, day: item.dayOrdinal) {
                                Text(date).typography(.caption).foregroundStyle(Palette.inkSecondary)
                            }
                        }
                        .frame(minHeight: Metrics.minTapTarget, alignment: .leading)
                        .fixedSize(horizontal: false, vertical: true)
                        .accessibilityElement(children: .combine)
                        .accessibilityIdentifier("preparation.history.practice.\(item.id)")
                    }
                }
            } header: {
                Text("Completed practices")
            }
            .listRowBackground(Palette.card)
        }
        .navigationTitle(plan.situation.title)
        .navigationBarTitleDisplayMode(.inline)
        .toolbar(.visible, for: .navigationBar)
        .brandPage()
    }
}

/// One situation's six rehearsals.
private struct SituationView: View {
    let situation: PracticeSituation
    let path: Path

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: Space.beside) {
                ScreenTitle(LocalizedStringKey(situation.title), subtitle: String(localized: "Pick the one that's closest."))
                if let scenarios = try? PrepareLibrary.scenarios(for: situation) {
                    ForEach(scenarios) { scenario in
                        NavigationLink { PrepareScenarioView(scenario: scenario, path: path) } label: {
                            PracticeRow(icon: situation.icon, path: path, title: scenario.title)
                                .padding(Inset.card)
                                .cardSurface()
                        }
                        .buttonStyle(PressableButtonStyle())
                        .accessibilityIdentifier("prepare.scenario.\(scenario.id)")
                    }
                } else {
                    Text("These rehearsals are unavailable. Choose another situation.")
                        .typography(.body).foregroundStyle(Palette.inkSecondary)
                }
            }
            .padding(.horizontal, Inset.page)
            .padding(.bottom, Space.section)
        }
        .foregroundStyle(Palette.ink)
        .background(Palette.ground.ignoresSafeArea())
        .navigationTitle("Rehearse")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar(.visible, for: .navigationBar)
    }
}

private struct PrepareScenarioView: View {
    let scenario: PrepareScenario
    let path: Path

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: Space.beside) {
                ScreenTitle(LocalizedStringKey(scenario.title), subtitle: String(localized: "Take a moment to find the words that work for you."))
                VStack(alignment: .leading, spacing: Space.beside) {
                    HStack(spacing: Space.beside) {
                        PipView(size: PipSize.small, idle: false)
                        Text("Before you begin").typography(.cardTitle)
                    }
                    Text(scenario.cue).typography(.body)
                        .fixedSize(horizontal: false, vertical: true)
                }
                .padding(Inset.card)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(Palette.goldTint, in: RoundedRectangle(cornerRadius: Metrics.cardRadius))
                if let quick = try? scenario.quickScript() {
                    RehearsalLink(style: PrimaryFillStyle(path: path)) {
                        RehearsalView(situation: scenario.situation, path: path, script: quick,
                                      backTitle: "Back to preparation")
                    } label: { Text("Quick practice · 1 part") }
                } else {
                    Text("Quick practice is unavailable. You can still try the full rehearsal.")
                        .typography(.caption).foregroundStyle(Palette.inkSecondary)
                }
                RehearsalLink(style: SecondaryFillStyle()) {
                    RehearsalView(situation: scenario.situation, path: path, script: scenario.script,
                                  backTitle: "Back to preparation")
                } label: { Text("Full rehearsal · 3 parts") }
                Text("No recording, scores or saved answers. You can stop whenever you want.")
                    .typography(.caption).foregroundStyle(Palette.inkSecondary)
            }
            .padding(.horizontal, Inset.page)
            .padding(.bottom, Space.section)
        }
        .foregroundStyle(Palette.ink)
        .background(Palette.ground.ignoresSafeArea())
        .navigationTitle("Prepare")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar(.visible, for: .navigationBar)
    }
}
