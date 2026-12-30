import StoreKit
import SwiftUI

struct ClimbView: View {
    let model: AppModel
    let profile: Profile
    /// Tab selection is explicit because hidden TabView content may remain mounted.
    var isActive = true
    /// Opens the Practice tab, from the "next step tomorrow" card.
    var onPractice: () -> Void = {}
    private var progress: PathProgress { profile.progress(for: profile.selectedPath) }
    private struct CompletionFeedback: Equatable {
        let path: Path
        let count: Int
    }
    private var completionFeedback: CompletionFeedback {
        CompletionFeedback(path: profile.selectedPath, count: progress.completedCount)
    }

    /// Climb shows one sheet at a time, held as one value (several `.sheet`s on one view drop presentations).
    private enum ClimbSheet: Identifiable {
        case step, next, steps, pro, welcome(last: Bool), moment, own(PersonalPractice), memory(Int), reminder, widget, event(EventSheet.Page), note(ReflectionTarget), camp(Int), flag(Int)
        var id: String {
            switch self {
            case .camp(let number): "camp-\(number)"
            case .step: "step"
            case .next: "next"
            case .memory(let step): "memory-\(step)"
            case .steps: "steps"
            case .pro: "pro"
            case .welcome: "welcome"
            case .moment: "moment"
            case .own(let item): "own-\(item.id)"
            case .flag(let number): "flag-\(number)"
            case .reminder: "reminder"
            case .widget: "widget"
            case .event: "event"
            case .note(let target): "note-\(target.id)"
            }
        }
    }
    @Environment(ToastCenter.self) private var toasts
    @State private var sheet: ClimbSheet?
    private func flag(_ value: ClimbSheet) -> Binding<Bool> {
        Binding(get: { sheet?.id == value.id }, set: { shown in
            if shown { sheet = value } else if sheet?.id == value.id { sheet = nil }
        })
    }
    private var showingSteps: Bool { get { sheet?.id == "steps" } nonmutating set { flag(.steps).wrappedValue = newValue } }
    private var showingPro: Bool { get { sheet?.id == "pro" } nonmutating set { flag(.pro).wrappedValue = newValue } }
    private var noteTarget: ReflectionTarget? {
        get { if case .note(let target) = sheet { target } else { nil } }
        nonmutating set { sheet = newValue.map { .note($0) } }
    }
    @State private var stepSheetHeight: CGFloat = 0
    @State private var reminderSheetHeight: CGFloat = 0
    /// The reminder is offered once, right after the first spark.
    @State private var reminderOfferPending = false
    @AppStorage(ReminderManager.offeredKey) private var reminderOffered = false
    /// Top of the bottom card in window space; the trail keeps Pip above it.
    @State private var panelTop: CGFloat = .infinity
    /// "path-day" of the completion card the user closed with Done (mockup 17 replaces it).
    @AppStorage("climb.closedCompletion") private var closedCompletion = ""
    /// +1 each time a step is completed on this path; drives the one celebration (DESIGN.md 8.3).
    @State private var celebration = 0
    /// Mockup 36: the summit, once when it's reached and from the summit card after.
    @State private var summitPending = false
    /// "See what's next" was tapped on the look back at Camp 1.
    @State private var plansPending = false
    /// The plans page is, or was just, on screen.
    @State private var plansOpen = false
    /// The day the plans were last closed: for a week from it, Camp 1 shows what's free first (board 185).
    @AppStorage(AppModel.plansClosedKey) private var plansClosedDay = 0
    private func plansQuiet(_ today: Int?) -> Bool {
        guard let today, plansClosedDay > 0 else { return false }
        return (plansClosedDay..<plansClosedDay + 7).contains(today)
    }
    /// "Rehearse it with Pip first": the step sheet closes, then the rehearsal opens full screen;
    /// "Go to today's step" at its end reopens the step.
    private enum ClimbCover: Identifiable {
        case step(StepFlow), own(OwnFlow), rehearsal, summit, openingLine(String), share(ShareMoment), ask(Challenge), friend(Challenge)
        var id: String {
            switch self {
            case .step(let flow): flow.id
            case .own(let flow): flow.id
            case .rehearsal: "rehearsal"
            case .openingLine: "openingLine"
            case .summit: "summit"
            case .share: "share"
            case .ask(let step): "ask-\(step.id)"
            case .friend(let step): "friend-\(step.id)"
            }
        }
    }
    @State private var cover: ClimbCover?
    /// Today's step is in front, as a page or as the sheet for one under way.
    private var stepIsOpen: Bool {
        if case .step = cover { return true }
        if case .step = sheet { return true }
        return false
    }
    @State private var coverAfterSheet: ClimbCover?
    @State private var coverAfterCover: ClimbCover?
    /// The step began on the page that is closing: Pip runs in once the trail is back.
    @State private var justStarted = false
    @State private var sendOff = 0
    /// The opening line chosen in that rehearsal, shown on the step until it's done. Memory only.
    @State private var practisedHandoff: RehearsalHandoff?
    @ViewBuilder private func stepFlowView(_ flow: StepFlow) -> some View {
        switch flow {
        case .start:
            if let today = model.day(for: profile), let challenge = model.next(for: profile) {
                StartStepFlow(model: model, challenge: challenge, progress: progress, preference: profile.preference,
                              today: today, person: profile.person,
                              practisedLine: practisedHandoff.flatMap { $0.target.matches(challenge, today: today) ? $0.line : nil },
                              rehearsalTitle: rehearsalRecommendation?.script.title,
                              rehearsalParts: rehearsalRecommendation?.script.steps.count ?? 3,
                              onSwap: model.curriculum?.otherExercise(profile: profile, path: path) == nil ? nil : {
                                  // The line rehearsed for the first exercise belongs to that one.
                                  practisedHandoff = nil
                                  Task { await model.swapNextExercise(path: path) }
                              },
                              onRehearse: { coverAfterCover = .rehearsal },
                              onStarted: { justStarted = true },
                              onFinish: { coverAfterCover = .step(.finish(challenge)) })
            }
        case .finish(let challenge): finishFlow(challenge)
        }
    }

    private func finishFlow(_ challenge: Challenge) -> some View {
        FinishStepFlow(model: model, subject: .step(challenge), path: path, completedBefore: progress.completedCount,
                       variant: progress.attempt?.variant ?? progress.completions.first(where: { $0.challengeID == challenge.id })?.variant, guess: progress.attempt?.expected ?? progress.completions.first(where: { $0.challengeID == challenge.id })?.expected,
                       sparksBefore: profile.sparks(for: path), earlierNote: earliestNote, campNames: campNames,
                       isFirst: !firstSparkShown && totalSteps == 0,
                       onFinished: {
                           // Before the page slides away, so the old "Step done" card never flashes behind it.
                           if let today = model.day(for: profile) { closedCompletion = "\(path.rawValue)-\(today)" }
                       },
                       onPlans: model.purchases.checked && !model.purchases.hasPro ? { plansPending = true } : nil)
    }

    /// Two exercises wait for a choice on the card for tomorrow.
    private var choosingTomorrow: Bool {
        // Asked as a page closes, when this view's own copy can still be from before the step was saved.
        guard case .ready(let profile) = model.launch else { return false }
        let path = profile.selectedPath
        guard let today = model.day(for: profile), profile.progress(for: path).completions.last?.dayOrdinal == today else { return false }
        return model.curriculum?.asksForNext(profile: profile, path: path) ?? false
    }

    /// The first day isn't over with the first step (boards 263 and 264).
    private enum OneMore { case step(Challenge), rehearsal }
    /// "That's enough for today", or the rehearsal was opened: the day it was said.
    @AppStorage("climb.enoughDay") private var enoughDay = 0
    private func oneMore(today: Int?) -> OneMore? {
        guard let today, enoughDay != today, totalSteps == 1, progress.completions.last?.dayOrdinal == today,
              progress.attempt?.dayOrdinal != today, !celebrationShowing(today: today) else { return nil }
        if profile.hasOneMore(on: path, today: today) { return model.next(for: profile).map { .step($0) } }
        // An event's plan has one step for each day, so there it's a rehearsal and not a step.
        guard profile.event?.path == path, rehearsalRecommendation != nil else { return nil }
        return switch profile.eventPhase(today: today) {
        case .counting, .unscheduled: .rehearsal
        case .today, .after, nil: nil
        }
    }
    /// Today's step is done and nothing more is offered: Pip can rest.
    private func isDone(today: Int?) -> Bool {
        guard let today, progress.completions.last?.dayOrdinal == today else { return false }
        return progress.attempt?.dayOrdinal != today && oneMore(today: today) == nil
    }
    /// The second step on the first day is offered or under way. Other questions wait for it.
    private var dayGoesOn: Bool {
        let today = model.day(for: profile)
        return progress.completions.last?.dayOrdinal == today && !isDone(today: today)
    }

    private var rehearsalCover: some View {
        let recommendation = rehearsalRecommendation
        let next = recommendation?.step
        let target = model.day(for: profile).flatMap { day in next.map { RehearsalStepTarget(challenge: $0, today: day) } }
        return NavigationStack {
            RehearsalView(situation: recommendation?.script.situation ?? RehearsalLibrary.defaultSituation(for: path), path: path, script: recommendation?.script, today: target,
                          onGoToStep: { model.requestRehearsedStep($0, line: $1) },
                          backTitle: "Back to Climb")
        }
    }
    private var rehearsalRecommendation: PracticeRecommendation? {
        let today = model.day(for: profile)
        let next = today.flatMap {
            profile.availability(on: path, today: $0, entitled: model.purchases.hasPro) == .ready ? model.next(for: profile) : nil
        }
        return try? RehearsalLibrary.recommendation(for: profile, today: today, step: next, curriculum: model.curriculum)
    }
    @AppStorage("climb.firstSparkShown") private var firstSparkShown = false
    private var totalSteps: Int { Path.allCases.reduce(0) { $0 + profile.progress(for: $1).completedCount } }
    /// The widget's one question. It waits for a quiet moment, and never follows the reminder's in one visit.
    @AppStorage(AppModel.widgetAskedKey) private var widgetAsked = false
    @State private var widgetAskPending = false
    @State private var askedThisVisit = false
    @State private var widgetSheetHeight: CGFloat = 0
    @State private var eventSheetHeight: CGFloat = 0
    /// The event's day, once its opening line was said on it, and once "How did it go?" was shown.
    @AppStorage("climb.eventLineSaid") private var eventLineSaid = 0
    @AppStorage("climb.eventAsked") private var eventAsked = 0
    @Environment(\.scenePhase) private var scenePhase
    /// +1 when a completed step reaches a camp (every 7th step): fireworks, once.
    @State private var campCelebration = 0
    /// Ids of the one-time Climb tips already seen (HView / ShowcaseView).
    @AppStorage("climb.seenTips") private var seenTips = ""
    @State private var coachVisible = false
    /// Tips show only for the state Climb was opened in: an action here (start, finish,
    /// change version) holds them until the next visit, so they never cover what you just did.
    @State private var tipsAllowedFor: String?
    private var tipsKey: String {
        "\(path.rawValue)-\(progress.completedCount)-\(progress.attempt?.challengeID ?? 0)-\(progress.attempt?.variant.rawValue ?? "")"
    }
    /// The app version Apple's rating prompt was last requested in: at most once per version.
    @AppStorage("review.askedVersion") private var reviewAskedVersion = ""
    /// A camp was reached: ask once the celebration is closed and they're back on the trail.
    @State private var reviewPending = false
    @Environment(\.requestReview) private var requestReview
    @Environment(TrailTravel.self) private var travel: TrailTravel?
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    private var path: Path { profile.selectedPath }
    private var campName: String? { model.curriculum?.campName(path: path, number: progress.currentCamp) }
    /// While a real event is coming up, it names the Climb on its own path; the day itself and
    /// the question after it reach them on any path.
    private func eventPhase(_ today: Int?) -> EventPhase? {
        guard let today, let phase = profile.eventPhase(today: today) else { return nil }
        if profile.event?.path == path { return phase }
        return switch phase {
        case .today, .after: phase
        case .counting, .unscheduled: nil
        }
    }
    /// On the day: only the opening line, once. Not over a step just finished or still to finish.
    private func openingLine(today: Int) -> String? {
        guard eventPhase(today) == .today, let event = profile.event, eventLineSaid != event.eventDay,
              !celebrationShowing(today: today), progress.attempt?.dayOrdinal != today,
              let line = model.curriculum?.openingLine(of: event), model.next(for: profile)?.say != line else { return nil }
        return line
    }
    @ViewBuilder private func screenTitle(today: Int?) -> some View {
        if let phase = eventPhase(today), let event = profile.event {
            let heading = phase.heading(for: event.situation)
            ScreenTitle(heading.title, subtitle: heading.line, subtitleAction: {
                if case .after = phase { sheet = .event(.after) } else { sheet = .event(.days) }
            })
            // At the two largest sizes "presentation" is wider than the page and would break in the middle.
            .dynamicTypeSize(...DynamicTypeSize.accessibility3)
        } else {
            // The line under the title opens the current camp's guide (mockup 27).
            ScreenTitle(LocalizedStringKey(path.title), subtitle: subtitle,
                        subtitleAction: { sheet = .camp(min(progress.completedCount / 7 + 1, 8)) })
        }
    }
    private var subtitle: String {
        if progress.reachedSummit { return String(localized: "Summit reached") }
        let step = String(localized: "Step \(progress.completedCount + 1) of 60")
        return campName.map { "\(step) · \($0)" } ?? step
    }

    var body: some View {
        baseScreen
            .fullScreenCover(item: $cover, onDismiss: coverDismissed) { coverContent($0) }
            .sheet(item: $sheet, onDismiss: sheetDismissed) { sheetContent($0) }
            .onChange(of: stepIsOpen, initial: true) { _, open in model.place.stepIsOpen = open }
            .onChange(of: model.climbRequest?.id, initial: true) { _, _ in presentPendingMoment() }
            .onChange(of: isActive) { _, active in if active { presentPendingMoment() } }
            .onChange(of: path) { _, _ in practisedHandoff = nil }
            .onChange(of: model.purchases.checked) { _, _ in presentPendingMoment() }
            .onChange(of: model.busy) { _, busy in if !busy { presentPendingMoment() } }
            .task(id: scenePhase) {
                if scenePhase == .background { askedThisVisit = false }
                guard scenePhase == .active, !widgetAsked, await model.canOfferWidgetSparks() else { return }
                do { try await Task.sleep(for: .seconds(1.2)) } catch { return }
                widgetAskPending = true
                presentPendingMoment()
            }
            .task {
                guard model.takeReminderOffer(), !reminderOffered else { return }
                // The trail first, then the question about tomorrow.
                do { try await Task.sleep(for: .seconds(1.2)) } catch { return }
                reminderOfferPending = true
                presentPendingMoment()
            }
    }

    /// Opens what a link, a reminder or the plans page asked for, once nothing else is on screen.
    /// It only opens a page: nothing is started or finished until the person confirms there.
    private func openRequested() {
        guard let request = model.climbRequest else { return }
        // Do not dismiss an editor, purchase, rehearsal or pending cover to open a link.
        guard isActive, !model.busy, cover == nil, sheet == nil, coverAfterSheet == nil else { return }
        guard !request.expired else { model.clearRequest(); return }
        if request.kind == .climb { model.clearRequest(); return }
        guard model.purchases.checked else { return }
        if case .friend(let invite) = request.kind {
            model.clearRequest()
            if let step = model.curriculum?.shared(invite) { cover = .friend(step) }
            else { model.message = String(localized: "This step isn't in your version of BoldShift yet. Update the app and tap the link again.") }
            return
        }
        guard let today = model.day(for: profile), let next = model.next(for: profile),
              profile.availability(on: path, today: today, entitled: model.purchases.hasPro) == .ready else {
            model.clearRequest()
            return
        }
        model.clearRequest()
        if let handoff = request.rehearsal {
            // Never open a substituted, completed, locked or next-day exercise.
            guard case .ready(let current) = model.launch, current.selectedPath == path,
                  let currentDay = model.day(for: current),
                  current.availability(on: path, today: currentDay, entitled: model.purchases.hasPro) == .ready,
                  handoff.target.matches(model.next(for: current), today: currentDay),
                  handoff.target.matches(next, today: today) else { return }
            practisedHandoff = handoff
        }
        let underWay = progress.attempt?.dayOrdinal == today && progress.attempt?.challengeID == next.id
        // Legacy unkeyed finish links open the ordinary step, never a finishing page.
        if request.kind == .finish, let key = request.activityKey {
            guard key == model.currentAttemptKey, underWay else { return }
            cover = .step(.finish(next))
        } else { openStep() }
    }

    private var timelineScreen: some View {
        let schedule: PeriodicTimelineSchedule = .periodic(from: .now, by: 60)
        return TimelineView(schedule) { context in
            let today = model.day(for: profile, date: context.date)
            screen(today: today)
                .task(id: EventCheck(today: today, busy: model.busy, active: isActive)) {
                    guard isActive, !model.busy, let today else { return }
                    await model.refitEvent(for: profile, today: today)
                    presentPendingMoment()
                }
        }
    }

    private var styledScreen: some View {
        timelineScreen
            .foregroundStyle(Palette.ink)
            .background(Palette.ground.ignoresSafeArea())
            .disabled(model.busy)
    }

    /// A new day, or a save that just ended: does the plan still fit, and is there a question to ask?
    private struct EventCheck: Equatable { let today: Int?; let busy: Bool; let active: Bool }

    private func shouldCelebrate(_ old: CompletionFeedback, _ new: CompletionFeedback) -> Bool {
        old.path == new.path && new.count == old.count + 1 && cover == nil
    }

    private var baseScreen: some View {
        let feedback = styledScreen.haptic(.finish, trigger: completionFeedback, condition: shouldCelebrate)
        return feedback.onChange(of: completionFeedback, initial: false, completionChanged)
    }

    private func completionChanged(_ old: CompletionFeedback, _ new: CompletionFeedback) {
        guard old.path == new.path, new.count == old.count + 1 else { return }
        celebration += 1
        practisedHandoff = nil
        if new.count % 7 == 0 && new.count <= 56 && cover == nil { campCelebration += 1 }
        if new.count >= 14 && (new.count % 7 == 0 || new.count == 60) { reviewPending = true }
        if new.count == 60 { summitPending = true }
        if totalSteps == 1 && !firstSparkShown {
            // Lit on the finishing page itself; what's left is the question about tomorrow.
            firstSparkShown = true
        }
        // Asked after the first spark; again on the next two steps if that visit ended before the question.
        if totalSteps <= 3 { reminderOfferPending = !reminderOffered }
        presentPendingMoment()
    }

    /// The one of their own that shows on the trail: the one under way, or the oldest waiting.
    private var ownChallenge: PersonalPractice? { profile.openChallenges.first }
    private func openOwn(_ item: PersonalPractice) {
        if item.isUnderWay { sheet = .own(item) } else { cover = .own(.open(item.id)) }
    }

    /// The step's page, or what to do when it's already under way.
    private func openStep() {
        let today = model.day(for: profile)
        if let attempt = progress.attempt, attempt.dayOrdinal == today { sheet = .step } else { cover = .step(.start) }
    }

    private func coverDismissed() {
        if justStarted {
            justStarted = false
            sendOff += 1
        }
        if let next = coverAfterCover {
            coverAfterCover = nil
            cover = next
        } else {
            presentPendingMoment()
        }
    }

    private func sheetDismissed() {
        if plansOpen, sheet == nil {
            plansOpen = false
            if let last = model.plansClosed() { sheet = .welcome(last: last); return }
        }
        if let next = coverAfterSheet { coverAfterSheet = nil; cover = next }
        else { presentPendingMoment() }
    }

    @ViewBuilder private func coverContent(_ current: ClimbCover) -> some View {
        switch current {
        case .step(let flow): stepFlowView(flow)
        case .own(let flow): OwnChallengeFlow(model: model, flow: flow)
        case .rehearsal: rehearsalCover
        case .openingLine(let line):
            OpeningLineView(line: line, path: profile.event?.path ?? path, situation: profile.event?.situation ?? .presentation) { eventLineSaid = profile.event?.eventDay ?? 0 }
        case .share(let moment): ShareMomentView(moment: moment, path: path)
        case .ask(let step):
            AskFriendView(step: step, second: model.curriculum?.isSecond(step) ?? false, path: path) {
                model.place.asked(step.id)
                toasts.show(String(localized: "Now you're both in."))
            }
        case .friend(let step): friendStepPage(step)
        case .summit: SummitView(model: model, profile: profile, onPractice: onPractice)
        }
    }

    /// A friend's step is done beside the climb; or it's today's step already.
    private func friendStepPage(_ step: Challenge) -> some View {
        let isNext = model.next(for: profile)?.id == step.id
        let same = profile.openChallenges.first { $0.friendStepID == step.id }
        let waiting = same ?? (profile.canJoinFriend(entitled: model.purchases.hasPro) ? nil : profile.openChallenges.first(where: \.isFromFriend))
        let blocked = !isNext && same == nil && waiting != nil
        return FriendStepView(step: step, second: model.curriculum?.isSecond(step) ?? false, path: path,
                              note: isNext ? "It's your next step too." : blocked ? "The last one with a friend is still waiting. Finish that one first."
                                  : "It waits beside your climb, for when you're ready.",
                              action: blocked ? String(localized: "See what's waiting") : String(localized: "I'm in"),
                              onAction: {
                                  if isNext { coverAfterCover = .step(.start); cover = nil; return }
                                  Task {
                                      let id = if let waiting { Optional(waiting.id) } else {
                                          await model.joinFriend(step, path: path)
                                      }
                                      guard let id else { return }
                                      coverAfterCover = .own(.open(id))
                                      cover = nil
                                  }
                              },
                              quiet: "Not today", onQuiet: { cover = nil })
            .disabled(model.busy)
    }

    @ViewBuilder private func sheetContent(_ current: ClimbSheet) -> some View {
        switch current {
        case .pro: ProView(model: model, profile: profile).onAppear { plansOpen = true }
        case .welcome(let last): WelcomeOfferSheet(model: model, profile: profile, isLast: last)
        case .camp(let number):
            CampGuide(progress: progress, path: path, initial: number, names: campNames, titles: stepTitles,
                      onPlans: model.purchases.checked && !model.purchases.hasPro ? { sheet = .pro } : nil,
                      flags: profile.campFlags.filter { $0.path == path }, onFlag: { sheet = .flag($0) }) {
                sheet = .steps
            }
        case .step: stepSheet
        case .memory(let step): StepMemoryView(model: model, path: path, step: step)
        case .next:
            if let step = model.curriculum?.resolved(profile: profile, path: path, day: progress.completedCount + 2) {
                TrayContainer {
                    NextStepTray(step: step, number: progress.completedCount + 2, path: path,
                                 needsPlan: progress.completedCount + 2 > 7 && model.purchases.checked && !model.purchases.hasPro,
                                 onClose: { sheet = nil }, onAllSteps: { sheet = .steps })
                }
            }
        case .reminder:
            ReminderOffer(model: model, path: path, onHeight: { reminderSheetHeight = $0 })
                .presentationDetents(dynamicTypeSize.isAccessibilitySize || reminderSheetHeight <= 0
                                     ? [.large] : [.height(reminderSheetHeight)])
        case .widget:
            WidgetSparksOffer(model: model, path: path, state: model.widgetState(for: profile), onHeight: { widgetSheetHeight = $0 })
                .presentationDetents(dynamicTypeSize.isAccessibilitySize || widgetSheetHeight <= 0
                                     ? [.large] : [.height(widgetSheetHeight)])
        case .event(let page):
            if let today = model.day(for: profile) {
                EventSheet(model: model, profile: profile, today: today, page: page, onHeight: { eventSheetHeight = $0 })
                    .presentationDetents(dynamicTypeSize.isAccessibilitySize || eventSheetHeight <= 0
                                         ? [.large] : [.height(eventSheetHeight)])
            }
        case .note(let target): ReflectionEditor(model: model, target: target)
        case .moment: BraveMomentSheet(model: model, path: path)
        case .own(let item):
            TrayContainer {
                OwnChallengeTray(model: model, item: item, path: path,
                                 onFinish: { coverAfterSheet = .own(.finish(item.id)); sheet = nil }, onClose: { sheet = nil })
            }
        case .flag(let number): CampFlagView(model: model, path: path, camp: number)
        case .steps:
            NavigationStack {
                ScrollView { AllStepsList(model: model, profile: profile).padding(Inset.page) }
                    .brandPage()
                    .navigationTitle("All steps")
                    .navigationBarTitleDisplayMode(.inline)
                    .toolbar {
                        // The line under the title opens the event for now, so the camps are reached from here.
                        if eventPhase(model.day(for: profile)) != nil {
                            ToolbarItem(placement: .cancellationAction) {
                                Button("Camps") { sheet = .camp(min(progress.currentCamp, 8)) }
                            }
                        }
                        ToolbarItem(placement: .confirmationAction) { Button("Done") { sheet = nil } }
                    }
            }
        }
    }

    private func presentPendingMoment() {
        guard isActive, !model.busy, cover == nil, sheet == nil, coverAfterSheet == nil else { return }
        if model.climbRequest != nil {
            openRequested()
            // Dropped/expired requests must not swallow an earned celebration.
            guard model.climbRequest == nil, cover == nil, sheet == nil else { return }
        }
        if plansPending {
            plansPending = false
            sheet = .pro
        } else if summitPending {
            summitPending = false
            if progress.reachedSummit { cover = .summit }
        } else if let day = profile.event?.eventDay, eventAsked != day,
                  case .after(let days) = eventPhase(model.day(for: profile)), days <= 7 {
            // Once by itself; the line under the title keeps the question for a week.
            eventAsked = day
            askedThisVisit = true
            sheet = .event(.after)
        } else if reminderOfferPending {
            // One question at a time: which step tomorrow comes first, and is seen before this one.
            guard !choosingTomorrow, !dayGoesOn else { return }
            reminderOfferPending = false
            Task {
                do { try await Task.sleep(for: .seconds(1.2)) } catch { return }
                guard await model.reminders.canOffer(), !Task.isCancelled, isActive, cover == nil, sheet == nil else { return }
                reminderOffered = true
                askedThisVisit = true
                sheet = .reminder
            }
        } else if reviewPending {
            askForReview()
        } else if widgetAskPending, !askedThisVisit, progress.attempt == nil, !dayGoesOn {
            widgetAskPending = false
            guard !widgetAsked, !model.widgetProgressEnabled else { return }
            widgetAsked = true
            askedThisVisit = true
            sheet = .widget
        }
    }

    @ViewBuilder private var stepSheet: some View {
        if let challenge = model.next(for: profile), let attempt = progress.attempt {
            // The sheet fits its content (DynamicHeightSheet pattern): no dead space
            // under the buttons; it only scrolls when the content is taller than the screen.
            ActiveStepCard(model: model, challenge: challenge, variant: attempt.variant,
                           onFinish: {
                               coverAfterSheet = .step(.finish(challenge))
                               sheet = nil
                           },
                           onChange: {
                               coverAfterSheet = .step(.start)
                               sheet = nil
                           },
                           onHeight: { stepSheetHeight = $0 })
            .background(Palette.card)
            .floatingSheetStyle()
            .presentationDetents(dynamicTypeSize.isAccessibilitySize || stepSheetHeight <= 0
                                 ? [.large] : [.height(stepSheetHeight)])
            .presentationDragIndicator(.visible)
        }
    }

    private var stepTitles: [String] { model.curriculum?.resolvedOrder(profile: profile, path: path).map(\.title) ?? [] }

    private func celebrationShowing(today: Int?) -> Bool {
        guard let today, progress.completions.last?.dayOrdinal == today else { return false }
        return closedCompletion != "\(path.rawValue)-\(today)"
    }

    /// Their first written note, for the "look how far you've come" line at a camp.
    private var earliestNote: (step: Int, text: String)? {
        for (index, completion) in progress.completions.enumerated() {
            if let text = completion.reflection?.trimmingCharacters(in: .whitespacesAndNewlines), !text.isEmpty {
                return (index + 1, text)
            }
        }
        return nil
    }

    private var campNames: [String] {
        (1...8).map { model.curriculum?.campName(path: path, number: $0) ?? "" }
    }

    @ViewBuilder private func screen(today: Int?) -> some View {
        if dynamicTypeSize.isAccessibilitySize {
            accessibleScreen(today: today)
        } else {
            trailScreen(today: today)
        }
    }

    /// Preserve the real step actions and earned progress without forcing
    /// an accessibility-size title and card into the trail's fixed viewport.
    private func accessibleScreen(today: Int?) -> some View {
        ScrollView {
            VStack(alignment: .leading, spacing: Space.peer) {
                screenTitle(today: today)
                bottomPanel(today: today)
                if let own = ownChallenge {
                    VStack(alignment: .leading, spacing: Space.beside) {
                        Text("Your own challenge").typography(.caption).foregroundStyle(Palette.inkSecondary)
                        Text(own.fullTitle).typography(.cardTitle).fixedSize(horizontal: false, vertical: true)
                        Button(own.isUnderWay ? "I did it" : "Open it") { openOwn(own) }.buttonStyle(SecondaryFillStyle())
                    }
                    .padding(Inset.card)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .cardSurface()
                }
                VStack(alignment: .leading, spacing: Space.beside) {
                    PipView(size: PipSize.small * CGFloat(progress.pipScale),
                            mood: progress.reachedSummit ? .celebrating : .happy,
                            idle: false)
                    Text("\(progress.completedCount) of 60 steps done")
                        .typography(.cardTitle).fixedSize(horizontal: false, vertical: true)
                    if let days = daysInARowText(model.daysInARow(for: profile)) {
                        Text(days).typography(.body).foregroundStyle(Palette.inkSecondary)
                    }
                    CampBar(done: progress.completedCount, path: path)
                    Button("All steps") { showingSteps = true }
                        .buttonStyle(SecondaryFillStyle())
                }
                .padding(Inset.card)
                .frame(maxWidth: .infinity, alignment: .leading)
                .cardSurface()
            }
            .padding(.horizontal, Inset.page)
            .padding(.vertical, Space.beside)
        }
        .clippedBelowStatusBar()
        .accessibilityIdentifier("climb.accessible")
    }

    private func trailScreen(today: Int?) -> some View {
        ZStack(alignment: .top) {
            Palette.skyTop.ignoresSafeArea()
            // Full-bleed trail behind the title and the bars, as in the mockup.
            JourneyCamera(progress: progress, path: path, today: today,
                          sparks: profile.sparks(for: path), daysInARow: today.map { profile.daysInARow(today: $0) } ?? 0,
                          onStepsBehind: { showingSteps = true }, onNext: { sheet = .next }, onCamp: { sheet = .camp($0) }, onPassed: { sheet = .memory($0) },
                          stepTitles: stepTitles, celebration: celebration,
                          pipIdle: isActive && sheet == nil && cover == nil && coverAfterSheet == nil && !coachVisible && model.message == nil,
                          doneToday: isDone(today: today),
                          offer: oneMore(today: today).map {
                              switch $0 {
                              case .step: String(localized: "Ready for one more?")
                              case .rehearsal: String(localized: "Want to say it once more?")
                              }
                          },
                          pipResting: isDone(today: today) && !celebrationShowing(today: today),
                          floor: panelTop,
                          eventDay: today.flatMap { openingLine(today: $0) } != nil,
                          campLimit: today.map { profile.availability(on: path, today: $0, entitled: model.purchases.hasPro) == .locked } ?? false,
                          plansQuiet: needsPro && plansQuiet(today),
                          sendOff: sendOff,
                          picked: profile.pickedNext(for: path))
            screenTitle(today: today)
                .padding(.horizontal, Inset.page)
                .padding(.top, Space.close)
            if !reduceMotion && isActive && cover == nil && sheet == nil {
                CampFireworks(path: path, trigger: campCelebration).ignoresSafeArea()
            }
        }
        // On the open side of the trail: Pip and its bubble stand on the right until the step is done,
        // so the sign fits below the bubble; after it, Pip rests on the left and the sparks move right.
        .overlay(alignment: signLeads(today: today) ? .bottomLeading : .bottomTrailing) {
            if let own = ownChallenge, !celebrationShowing(today: today), travel?.isMoving != true {
                OwnSign(item: own) { openOwn(own) }
                    .padding(.horizontal, Space.close)
                    .transition(.opacity)
            }
        }
        .safeAreaInset(edge: .bottom, spacing: 0) {
            bottomPanel(today: today)
                .animation(Motion.finish(reduceMotion), value: celebration)
                .onGeometryChange(for: CGFloat.self) { $0.frame(in: .global).minY } action: { panelTop = $0 }
                .padding(.horizontal, Inset.page)
                .padding(.bottom, Space.beside)
        }
        // After the bottom card, so the dimming covers it and the Gentle link can be a target.
        // Tips wait until today's completion card is closed: they never interrupt a celebration.
        .coachMarks(active: progress.completedCount >= 1 && sheet == nil && cover == nil && travel?.isMoving != true
                    && !celebrationShowing(today: today) && oneMore(today: today) == nil && tipsKey == tipsAllowedFor, seen: $seenTips,
                    onVisibilityChange: { coachVisible = $0 })
        .onAppear { tipsAllowedFor = tipsKey }

    }

    private func signLeads(today: Int?) -> Bool { isDone(today: today) }

    @ViewBuilder private func bottomPanel(today: Int?) -> some View {
        if let today, let line = openingLine(today: today) {
            openingLineCard(line)
        } else if let today {
            challengeSection(today: today)
        } else {
            BarCard { Text("Today's date couldn't be worked out. Your progress is safe.").typography(.body) }
        }
    }

    private func openingLineCard(_ line: String) -> some View {
        BarCard {
            VStack(alignment: .leading, spacing: Space.tight) {
                Text("Before you go in").typography(.caption).textCase(.uppercase).foregroundStyle(Palette.inkSecondary)
                Text("Say your opening line").typography(.cardTitle)
                Text("Once, out loud. One minute.").typography(.caption).foregroundStyle(Palette.inkSecondary)
            }
            Spacer(minLength: 0)
            BarButton(title: String(localized: "Start"), path: path) { cover = .openingLine(line) }
        }
    }

    /// The first day's second step has a card of its own until it's begun; then it's a step like any other.
    private func stage(today: Int) -> JourneyAvailability {
        progress.attempt?.dayOrdinal == today
            ? profile.availability(on: path, today: today, entitled: model.purchases.hasPro)
            : progress.availability(today: today, entitled: model.purchases.hasPro)
    }

    private func oneMoreCard(_ more: OneMore, today: Int) -> some View {
        momentCard {
            VStack(alignment: .leading, spacing: Space.tight) {
                Group {
                    switch more {
                    case .step(let next): Text("Step \(next.day) · If you like")
                    case .rehearsal: Text("Private · If you like")
                    }
                }
                .typography(.caption).textCase(.uppercase).tracking(0.5).foregroundStyle(Palette.goldText)
                Group {
                    switch more {
                    case .step(let next): Text(next.title)
                    case .rehearsal: Text("Rehearse it with Pip")
                    }
                }
                .typography(.cardTitle)
                .fixedSize(horizontal: false, vertical: true)
                .accessibilityIdentifier("more.title")
            }
            VStack(spacing: Space.tight) {
                switch more {
                case .step(let next):
                    PrimaryButton(title: String(localized: "Start step \(next.day)"), path: path) { openStep() }
                case .rehearsal:
                    PrimaryButton(title: String(localized: "Start rehearsal"), path: path) {
                        enoughDay = today
                        cover = .rehearsal
                    }
                }
                QuietButton(title: "That's enough for today") {
                    withAnimation(Motion.change(reduceMotion)) { enoughDay = today }
                    presentPendingMoment()
                }
            }
        }
    }

    @ViewBuilder private func challengeSection(today: Int) -> some View {
        switch stage(today: today) {
        case .summit:
            if progress.completions.last?.dayOrdinal == today && !closedCompletion.hasSuffix("-\(today)") { completionCard } else {
                momentCard {
                    VStack(alignment: .leading, spacing: Space.tight) {
                        Text("All 8 camps · Step 60").typography(.caption).textCase(.uppercase).foregroundStyle(Palette.goldText)
                        Text("60 steps of courage").typography(.cardTitle)
                    }
                    // Reaching the top isn't the end: the next climb is named here, not a page away.
                    if let nextPath = profile.nextPath(entitled: model.purchases.hasPro) {
                        Button(profile.startTitle(nextPath)) { Task { await model.select(nextPath) } }
                            .buttonStyle(PrimaryFillStyle(path: nextPath))
                            .disabled(model.busy)
                            .accessibilityIdentifier("summit.next")
                        momentButtons {
                            Button("Celebrate") { cover = .summit }.buttonStyle(SecondaryFillStyle())
                        } primary: {
                            Button("Keep practising", action: onPractice).buttonStyle(SecondaryFillStyle())
                        }
                    } else {
                        momentButtons {
                            Button("Celebrate") { cover = .summit }.buttonStyle(SecondaryFillStyle())
                        } primary: {
                            Button("Keep practising", action: onPractice).buttonStyle(PrimaryFillStyle(path: path))
                        }
                    }
                }
            }
        case .clockBehind:
            BarCard { Text("The date is earlier than your last saved step. Your progress is safe.").typography(.body) }
        case .completeToday:
            if closedCompletion == "\(path.rawValue)-\(today)", needsPro {
                // Nothing opens tomorrow without Pro, so don't promise it.
                limitCard(today: today).transition(.opacity)
            } else if let more = oneMore(today: today) {
                oneMoreCard(more, today: today).transition(.opacity)
            } else if closedCompletion == "\(path.rawValue)-\(today)" {
                tomorrowCard.transition(.opacity)
            } else {
                completionCard
                    .transition(reduceMotion ? .opacity : .move(edge: .bottom).combined(with: .opacity))
            }
        case .locked:
            if !model.purchases.checked {
                BarCard { ProgressView("Checking access").frame(maxWidth: .infinity) }
            } else {
                limitCard(today: today)
            }
        case .ready:
            if let challenge = model.next(for: profile),
               progress.pipState(today: today) == .returning, progress.attempt?.dayOrdinal != today {
                // Welcome back, without a missed-days count or a forced escalation.
                let suggestion = progress.suggestion(today: today, preference: profile.preference)
                let offered = challenge.supports(suggestion.variant) ? suggestion.variant : .standard
                let gentle = offered == .gentle
                let privateFirst = offered == .alternative
                momentCard {
                    let eyebrow = Text("Step \(challenge.day) · Whenever you're ready").typography(.caption).textCase(.uppercase)
                        .foregroundStyle(Palette.inkSecondary)
                    let tag = Text(privateFirst ? "Private first" : "Gentle first").typography(.caption).foregroundStyle(Palette.goldText)
                        .padding(.horizontal, Space.close).padding(.vertical, Space.tight)
                        .background(Palette.goldTint, in: RoundedRectangle(cornerRadius: Metrics.labelRadius))
                    ViewThatFits(in: .horizontal) {
                        HStack {
                            eyebrow.lineLimit(1)
                            Spacer(minLength: Space.close)
                            if gentle || privateFirst { tag }
                        }
                        VStack(alignment: .leading, spacing: Space.tight) {
                            eyebrow.fixedSize(horizontal: false, vertical: true)
                            if gentle || privateFirst { tag }
                        }
                    }
                    Text(challenge.title).typography(.cardTitle)
                    Text(privateFirst ? "Keep practising privately if you like. Nothing was lost, and there's no catching up to do."
                         : gentle ? "Pip suggests the gentle version. Nothing was lost, and there's no catching up to do."
                         : "Nothing was lost, and there's no catching up to do. Pick it up whenever it suits you.")
                        .typography(.body).foregroundStyle(Palette.inkSecondary).fixedSize(horizontal: false, vertical: true)
                    // The step's page first: it says what to do, with the gentle version chosen.
                    Button(privateFirst ? "Start privately" : gentle ? "Start gently" : "Start") { openStep() }
                        .buttonStyle(PrimaryFillStyle(path: path))
                        .padding(.top, Space.tight)
                }
            } else if let challenge = model.next(for: profile) {
                let active = progress.attempt.flatMap { $0.challengeID == challenge.id && $0.dayOrdinal == today ? $0 : nil }
                BarCard {
                    VStack(alignment: .leading, spacing: Space.tight) {
                        Text(active == nil ? stepEyebrow(challenge.day) : String(localized: "Step \(challenge.day) · Doing it now"))
                            .typography(.caption).textCase(.uppercase).foregroundStyle(Palette.inkSecondary)
                        // What to do, in a few words: worth a second line rather than a cut.
                        Text(challenge.title).typography(.cardTitle)
                            .lineLimit(dynamicTypeSize.isAccessibilitySize ? nil : 2)
                            .fixedSize(horizontal: false, vertical: true)
                        // Daily time 2 minutes (or a recent "too hard") makes gentle the suggestion.
                        let suggestion = progress.recommendation(today: today, preference: profile.preference)
                        let suggestsGentle = challenge.supports(.gentle) && suggestion == .gentle
                        let suggestsPrivate = challenge.supports(.alternative) && suggestion == .alternative
                        Button(active != nil ? "What to do"
                               : suggestsPrivate ? "Private version suggested"
                               : suggestsGentle ? "Gentle version suggested"
                               : challenge.supports(.gentle) ? "Gentle version available" : "See details") {
                            openStep()
                        }
                        .typography(.caption)
                        .foregroundStyle(Palette.accent(for: path))
                        .underline()
                        // A 44 pt tap area that takes only 30 pt of the card's height.
                        .frame(minHeight: Metrics.minTapTarget, alignment: .leading)
                        .contentShape(Rectangle())
                        .padding(.vertical, dynamicTypeSize.isAccessibilitySize ? 0 : -Space.close)
                        .coachMark(CoachMark(id: "gentle", order: 2, title: String(localized: "A gentler version, any day"),
                                             message: String(localized: "Every step has a smaller version. Pick it whenever today calls for it. It still counts.")))
                    }
                    Spacer(minLength: 0)
                    if active != nil {
                        BarButton(title: String(localized: "I did it"), path: path) { cover = .step(.finish(challenge)) }
                    } else {
                        BarButton(title: String(localized: "Start"), path: path) { openStep() }
                    }
                }
            }
        }
    }

    /// The next step is one Pro opens, and this person doesn't have it.
    private var needsPro: Bool {
        progress.completedCount >= 7 && !progress.reachedSummit && model.purchases.checked && !model.purchases.hasPro
    }
    /// "path-steps-day" the full limit card was first seen; from the next day it's one line.
    @AppStorage("climb.limitCardSeen") private var limitCardSeen = ""

    /// The free steps are done, or a plan has ended. The full card on the day it first appears,
    /// then one quiet line. Reaching the first camp is an achievement; a lapsed plan must not
    /// imply that someone who went further is back there.
    @ViewBuilder private func limitCard(today: Int) -> some View {
        let firstCamp = progress.completedCount == 7
        let place = "\(path.rawValue)-\(progress.completedCount)-"
        let next = progress.completedCount + 1
        let title = model.curriculum?.resolved(profile: profile, path: path, day: next)?.title ?? ""
        let camp = campNames[safe: progress.completedCount / 7] ?? ""
        if plansQuiet(today) {
            momentCard {
                Text("What's free today").typography(.title)
                Text(ownChallenge == nil ? "Practise with Pip, or do one of your own." : "Practise with Pip, as often as you like.")
                    .typography(.body).foregroundStyle(Palette.inkSecondary).fixedSize(horizontal: false, vertical: true)
                if ownChallenge == nil {
                    momentButtons {
                        Button("Add your own") { cover = .own(.add) }.buttonStyle(SecondaryFillStyle())
                    } primary: {
                        Button("Practise", action: onPractice).buttonStyle(PrimaryFillStyle(path: path))
                    }
                } else {
                    Button("Practise", action: onPractice).buttonStyle(PrimaryFillStyle(path: path)).padding(.top, Space.tight)
                }
                TaskLink(title: progress.completedCount / 7 < 8 ? "Camp \(progress.completedCount / 7 + 1) with Pro" : "The summit with Pro", path: path) { showingPro = true }
                    .frame(maxWidth: .infinity)
            }
        } else if limitCardSeen.hasPrefix(place) && limitCardSeen != "\(place)\(today)" {
            BarCard {
                VStack(alignment: .leading, spacing: Space.tight) {
                    Text("Step \(next) · With Pro").typography(.caption).textCase(.uppercase).foregroundStyle(Palette.inkSecondary)
                    Text(title).typography(.cardTitle)
                        .lineLimit(dynamicTypeSize.isAccessibilitySize ? nil : 1)
                        .minimumScaleFactor(dynamicTypeSize.isAccessibilitySize ? 1 : 0.85)
                    Button("Practise for free", action: onPractice)
                        .typography(.caption).foregroundStyle(Palette.accent(for: path)).underline()
                        .frame(minHeight: Metrics.minTapTarget, alignment: .leading)
                        .contentShape(Rectangle())
                        .padding(.vertical, dynamicTypeSize.isAccessibilitySize ? 0 : -Space.close)
                }
                Spacer(minLength: 0)
                BarButton(title: String(localized: "See plans"), path: path) { showingPro = true }
            }
        } else {
            momentCard {
                Text(firstCamp ? String(localized: "Camp 1 reached · 7 steps of courage")
                     : String(localized: "\(progress.completedCount) steps of courage"))
                    .typography(.caption).textCase(.uppercase).tracking(0.5).foregroundStyle(Palette.goldText)
                    .fixedSize(horizontal: false, vertical: true)
                Text(firstCamp ? "You made it to Camp 1." : "Your progress is still here.")
                    .typography(.title).fixedSize(horizontal: false, vertical: true)
                Text(firstCamp ? "Next is Camp 2, \(camp). BoldShift Pro opens it and the rest of the trail. Your sparks and journal stay yours either way."
                     : "Next is step \(next), \(title). It opens with BoldShift Pro. Your sparks and journal stay yours either way.")
                    .typography(.body).foregroundStyle(Palette.inkSecondary).fixedSize(horizontal: false, vertical: true)
                momentButtons {
                    Button("Practise for free", action: onPractice).buttonStyle(SecondaryFillStyle())
                } primary: {
                    Button("Keep climbing") { showingPro = true }.buttonStyle(PrimaryFillStyle(path: path))
                }
                if firstCamp {
                    TaskLink(title: "Show a friend", path: path) { cover = .share(shareMoment) }.frame(maxWidth: .infinity)
                }
            }
            .onAppear { limitCardSeen = "\(place)\(today)" }
        }
    }

    /// Boards 175 and 176: after today's step, tomorrow's. First a choice of its two exercises,
    /// then the one it will be with one true reason to come back for it.
    @ViewBuilder private var tomorrowCard: some View {
        Group {
            if let curriculum = model.curriculum, curriculum.asksForNext(profile: profile, path: path) {
                TomorrowChoice(choices: curriculum.nextChoices(profile: profile, path: path), step: progress.completedCount + 1, path: path) { choice in
                    if await model.pickNextExercise(choice) {
                        AccessibilityNotification.Announcement(String(localized: "Tomorrow: \(choice.title)")).post()
                    }
                }
                .transition(.opacity)
            } else {
                tomorrowNext.transition(.opacity)
            }
        }
        .animation(Motion.finish(reduceMotion), value: profile.pickedNext(for: path))
    }

    private var shareMoment: ShareMoment {
        ShareMoment(count: progress.completedCount, step: model.stepTitle(progress.completedCount, profile: profile))
    }

    private var tomorrowNext: some View {
        VStack(alignment: .leading, spacing: Space.beside) {
            if let next = model.next(for: profile) {
                TomorrowStep(step: next, second: model.curriculum?.isSecond(next) ?? false)
                    .accessibilityIdentifier("tomorrow.next")
                if let reason = model.curriculum?.reason(for: next, profile: profile) {
                    TrueLine(text: reason.line).accessibilityIdentifier("tomorrow.reason")
                }
            }
            // The first evening is only about tomorrow; what else there is starts with the second step.
            if totalSteps > 1 {
                tomorrowExtras
            } else if let today = model.day(for: profile), profile.hasOneMore(on: path, today: today) {
                TaskLink(title: "Do it today after all", path: path) { openStep() }.frame(maxWidth: .infinity)
            }
        }
        .padding(Inset.card)
        .frame(maxWidth: .infinity, alignment: .leading)
        .cardSurface(.floating)
    }

    private var tomorrowExtras: some View {
        VStack(alignment: .leading, spacing: Space.beside) {
            if let next = model.next(for: profile), model.curriculum?.canInvite(to: next) == true {
                Button { cover = .ask(next) } label: {
                    Label(model.place.askedStep == next.id ? "Ask someone else" : "Do it with a friend", systemImage: "person.2")
                }
                .buttonStyle(SecondaryFillStyle())
                .accessibilityIdentifier("tomorrow.friend")
            }
            let links = dynamicTypeSize.isAccessibilitySize
                ? AnyLayout(VStackLayout(alignment: .leading, spacing: 0)) : AnyLayout(HStackLayout(spacing: Space.peer))
            links {
                TaskLink(title: "Did something brave?", path: path) { sheet = .moment }
                // At a camp there's something to show.
                if shareMoment.isMilestone {
                    TaskLink(title: "Show a friend", path: path) { cover = .share(shareMoment) }
                } else if ownChallenge == nil {
                    TaskLink(title: "Add your own", path: path) { cover = .own(.add) }
                }
            }
            .frame(maxWidth: .infinity)
        }
    }

    /// What the rating changes, in plain words. Mirrors `PathProgress.recommendation`.
    private func ratingReply(_ rating: DifficultyRating, after variant: Variant) -> LocalizedStringKey {
        let next = progress.completions.last.map {
            progress.recommendation(today: $0.dayOrdinal + 1, preference: profile.preference)
        }
        return switch rating {
        case .hard: next == .alternative
            ? "Thanks for telling us. Your next step will suggest private practice."
            : "Thanks for telling us. Your next step will suggest the gentle version."
        case .right: variant == .alternative && next == .gentle
            ? "Private practice is going well. Next time there's a small real-life step if you want it."
            : variant == .gentle && next == .standard
            ? "Gentle is going well. Next time the full step is here if you want it."
            : "Good. Your next step stays at this pace."
        case .easy: next == .alternative
            ? "Noted. Private practice is still available next time."
            : variant == .alternative && next == .gentle
            ? "Noted. Next time there's a small real-life step if you want it."
            : profile.preference == .gentle
            ? "Noted. Your steps stay short, as you chose. You can pick the full version any day."
            : next == .gentle
            ? "Noted. You can keep going gently or choose another version."
            : "Noted. The full version is here if you want it."
        }
    }

    private func askForReview() {
        let version = Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? ""
        guard reviewAskedVersion != version else { reviewPending = false; return }
        Task {
            do { try await Task.sleep(for: .seconds(3)) } catch { return }
            // Something opened meanwhile: ask once that's closed.
            guard reviewPending, isActive, cover == nil, sheet == nil, coverAfterSheet == nil else { return }
            reviewPending = false
            reviewAskedVersion = version
            requestReview()
        }
    }

    /// Two buttons side by side, stacked when large text needs the width.
    private func momentButtons<A: View, B: View>(@ViewBuilder _ secondary: () -> A, @ViewBuilder primary: () -> B) -> some View {
        let secondary = secondary(), primary = primary()
        return Group {
            if dynamicTypeSize.isAccessibilitySize {
                VStack(spacing: Space.beside) { primary; secondary }
            } else {
                ViewThatFits(in: .horizontal) {
                    HStack(spacing: Space.beside) { secondary; primary }
                    VStack(spacing: Space.beside) { primary; secondary }
                }
            }
        }
        .padding(.top, Space.tight)
    }

    /// The taller bottom card used by moments (Camp 1 reached, welcome back).
    private func momentCard<Content: View>(@ViewBuilder _ content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: Space.beside) { content() }
            .lineLimit(nil)
            .padding(Inset.card)
            .frame(maxWidth: .infinity, alignment: .leading)
            .cardSurface(.floating)
    }

    /// "Step 2 · Camp 1 in 5", as on the mockup's bottom bar.
    private func stepEyebrow(_ step: Int) -> String {
        let camp = (step - 1) / 7 + 1
        guard camp <= 8 else { return String(localized: "Step \(step) · Final stretch") }
        let away = camp * 7 - step
        return away == 0 ? String(localized: "Step \(step) · Camp \(camp) today")
            : String(localized: "Step \(step) · Camp \(camp) in \(away)")
    }

    private var completionCard: some View {
        VStack(alignment: .leading, spacing: Space.beside) {
            HStack(spacing: Space.beside) {
                Image(systemName: "checkmark")
                    .font(.body.weight(.heavy))
                    .foregroundStyle(Palette.onAction)
                    .frame(width: 30, height: 30)
                    .background(Palette.fill(for: path), in: Circle())
                    .symbolEffect(.bounce, options: .nonRepeating, value: reduceMotion ? 0 : celebration)
                    .accessibilityHidden(true)
                Text(progress.reachedSummit ? "Summit reached."
                     : progress.completedCount % 7 == 0 ? "Camp \(progress.completedCount / 7) reached."
                     : "Step \(progress.completedCount), done.")
                    .typography(.title)
                    .accessibilityAddTraits(.isHeader)
            }
            Text(progress.reachedSummit ? "Look how far you've come. Keep practising whenever you like."
                 : needsPro || dayGoesOn || totalSteps == 1 ? "That took courage. Pip is a little brighter."
                 : "That took courage. Pip is a little brighter, and your next step is ready tomorrow.")
                .typography(.body).foregroundStyle(Palette.inkSecondary)
            if let last = progress.completions.last {
                Eyebrow("How challenging was it? · Optional")
                let choices = dynamicTypeSize.isAccessibilitySize
                    ? AnyLayout(VStackLayout(spacing: Space.close))
                    : AnyLayout(HStackLayout(spacing: Space.close))
                choices {
                    ForEach([DifficultyRating.easy, .right, .hard], id: \.self) { rating in
                        let on = last.rating == rating
                        Button {
                            Task { await model.rate(path: path, id: last.challengeID, rating: rating) }
                        } label: {
                            Text(rating == .easy ? "Too easy" : rating == .right ? "Just right" : "Too hard")
                                .typography(.caption)
                                .lineLimit(dynamicTypeSize.isAccessibilitySize ? nil : 1)
                                .minimumScaleFactor(dynamicTypeSize.isAccessibilitySize ? 1 : 0.8)
                                .foregroundStyle(on ? Palette.accent(for: path) : Palette.ink)
                                .frame(maxWidth: .infinity, minHeight: 48)
                                .choiceSurface(on, path: path)
                        }
                        .buttonStyle(PressableButtonStyle())
                        .accessibilityAddTraits(on ? .isSelected : [])
                    }
                }
                .haptic(.choose, trigger: last.rating)
                choices {
                    Button(last.reflection == nil ? "Add a note" : "Edit note") {
                        noteTarget = ReflectionTarget(path: path, completion: last)
                    }
                    .buttonStyle(SecondaryFillStyle())
                    Button("Done") {
                        withAnimation(Motion.change(reduceMotion)) {
                            closedCompletion = "\(path.rawValue)-\(last.dayOrdinal)"
                        }
                    }
                    .buttonStyle(PrimaryFillStyle(path: path))
                }
                .padding(.top, Space.tight)
                if let rating = last.rating {
                    Text(ratingReply(rating, after: last.variant))
                        .typography(.caption)
                        .foregroundStyle(Palette.inkSecondary)
                        .fixedSize(horizontal: false, vertical: true)
                        .id(rating)
                        .transition(.opacity)
                }
            }
        }
        .padding(Inset.card)
        .frame(maxWidth: .infinity, alignment: .leading)
        .cardSurface(.floating)
        .animation(Motion.crossFade, value: progress.completions.last?.rating)
    }
}

extension TomorrowReason {
    var line: LocalizedStringKey {
        switch self {
        case .easierKind(let scene):
            switch scene {
            case .notice: "Your last quiet one felt easier than you guessed."
            case .ask: "Your last question felt easier than you guessed."
            case .talk: "Your last chat felt easier than you guessed."
            case .speak: "Last time you spoke, it felt easier than you guessed."
            case .decline: "Your last no felt easier than you guessed."
            case .call, .message: "Your last one felt easier than you guessed."
            }
        case .general(let encouragement): encouragement.line
        case .picked(let reason): reason.line
        }
    }
}

/// "Which one tomorrow?": the step's two exercises, side by side. One tap settles it; leaving it is fine too.
private struct TomorrowChoice: View {
    let choices: [Challenge]
    let step: Int
    let path: Path
    let onPick: (Challenge) async -> Void
    @State private var tapped: Int?
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        VStack(alignment: .leading, spacing: Space.beside) {
            VStack(alignment: .leading, spacing: Space.tight) {
                Text("Which one tomorrow?").typography(.title).accessibilityAddTraits(.isHeader)
                Text("Pick one. If you don't, Pip will.").typography(.body).foregroundStyle(Palette.inkSecondary)
            }
            .fixedSize(horizontal: false, vertical: true)
            let layout = dynamicTypeSize.isAccessibilitySize
                ? AnyLayout(VStackLayout(spacing: Space.beside)) : AnyLayout(HStackLayout(alignment: .top, spacing: Space.beside))
            layout { ForEach(choices, id: \.id) { option($0) } }
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(Inset.card)
        .frame(maxWidth: .infinity, alignment: .leading)
        .cardSurface(.floating)
        .haptic(.choose, trigger: tapped) { _, new in new != nil }
        .sound(.choose, trigger: tapped) { _, new in new != nil }
        .task(id: tapped) {
            guard let tapped, let choice = choices.first(where: { $0.id == tapped }) else { return }
            // Long enough to see which one was taken, as on every other question.
            do { try await Task.sleep(for: .seconds(Motion.answerPause)) } catch { return }
            await onPick(choice)
            self.tapped = nil
        }
    }

    private func option(_ choice: Challenge) -> some View {
        Button {
            guard tapped == nil else { return }
            withAnimation(Motion.choose(reduceMotion)) { tapped = choice.id }
        } label: {
            VStack(alignment: .leading, spacing: 0) {
                if !dynamicTypeSize.isAccessibilitySize {
                    TaskSceneView(scene: choice.scene ?? .speak, second: choice.id != choices.first?.id, step: step, showsPip: false).frame(height: 104)
                }
                VStack(alignment: .leading, spacing: Space.tight) {
                    Text(choice.title).typography(.label).foregroundStyle(Palette.ink)
                    if let skill = choice.skill {
                        Text(skill.title).typography(.caption).foregroundStyle(Palette.inkSecondary)
                    }
                }
                .multilineTextAlignment(.leading)
                .fixedSize(horizontal: false, vertical: true)
                .padding(Inset.row)
                Spacer(minLength: 0)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            .clipShape(RoundedRectangle(cornerRadius: Metrics.optionRadius))
            .choiceSurface(tapped == choice.id, path: path)
        }
        .buttonStyle(PressableButtonStyle())
        .accessibilityAddTraits(tapped == choice.id ? .isSelected : [])
        .accessibilityIdentifier("tomorrow.choice")
    }
}

/// The floating bar above the tab bar (DESIGN.md 9, Today bar).
private struct BarCard<Content: View>: View {
    @ViewBuilder var content: Content
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    var body: some View {
        let layout = dynamicTypeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: Space.beside))
            : AnyLayout(HStackLayout(spacing: Space.beside))
        layout { content }
            .padding(.vertical, Inset.row).padding(.leading, Inset.button).padding(.trailing, Inset.row)
            .frame(maxWidth: .infinity, alignment: .leading)
            .cardSurface(.floating)
    }
}

private struct BarButton: View {
    let title: String
    let path: Path
    let action: () -> Void
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @Environment(\.isEnabled) private var enabled
    var body: some View {
        Button(action: action) {
            Text(title).typography(.button)
                .multilineTextAlignment(.center)
                .foregroundStyle(enabled ? Palette.onAction : Palette.inkSecondary)
                .padding(.horizontal, Inset.button)
                .padding(.vertical, dynamicTypeSize.isAccessibilitySize ? Space.close : 0)
                .frame(maxWidth: dynamicTypeSize.isAccessibilitySize ? .infinity : nil, minHeight: 48)
                .background(enabled ? Palette.action(for: path) : Palette.control, in: RoundedRectangle(cornerRadius: Metrics.buttonRadius))
                .background(alignment: .bottom) {
                    RoundedRectangle(cornerRadius: Metrics.buttonRadius)
                        .fill(enabled ? Palette.actionDeep(for: path) : Palette.hairline).offset(y: Metrics.buttonLip)
                }
                .padding(.bottom, Metrics.buttonLip)
        }
        .buttonStyle(PressableButtonStyle())
    }
}

/// The step under way: what to do, then one button; the two quiet ones wait below it (board 129).
private struct ActiveStepCard: View {
    let model: AppModel
    let challenge: Challenge
    let variant: Variant
    let onFinish: () -> Void
    /// The step is put back and its page opens again.
    let onChange: () -> Void
    let onHeight: (CGFloat) -> Void
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: Space.section) {
                VStack(alignment: .leading, spacing: Space.beside) {
                    Text("Step \(challenge.day) of 60 · \(variant.title) version")
                        .typography(.caption).textCase(.uppercase).foregroundStyle(Palette.inkSecondary)
                    Text(challenge.title).typography(.display).accessibilityAddTraits(.isHeader)
                    Text(challenge.text(for: variant) ?? challenge.description).typography(.cardTitle)
                        .fixedSize(horizontal: false, vertical: true)
                    if let say = challenge.say { SayCard(text: say) }
                    Text("Somewhere safe and suitable. Stop whenever you need to.")
                        .typography(.caption).foregroundStyle(Palette.inkSecondary)
                }
                VStack(spacing: Space.close) {
                    PrimaryButton(title: String(localized: "I did it"), path: challenge.path, action: onFinish)
                    let quiet = dynamicTypeSize.isAccessibilitySize
                        ? AnyLayout(VStackLayout(spacing: 0)) : AnyLayout(HStackLayout(spacing: 0))
                    quiet {
                        StepCueControl(model: model, challenge: challenge)
                        SideButton(title: "Change step", symbol: "arrow.triangle.2.circlepath") {
                            Task {
                                await model.deferAttempt(path: challenge.path)
                                onChange()
                            }
                        }
                        .disabled(model.busy)
                    }
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal, Inset.page)
            .padding(.top, Space.section)
            .padding(.bottom, Space.close)
            .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { onHeight($0) }
        }
        .scrollBounceBehavior(.basedOnSize)
    }
}

/// Stable-size camera surface: only the artwork transitions. The challenge
/// controls do not move when the user switches between Trail and Map.
private struct JourneyCamera: View {
    let progress: PathProgress
    let path: Path
    let today: Int?
    let sparks: Int
    let daysInARow: Int
    let onStepsBehind: () -> Void
    let onNext: () -> Void
    let onCamp: (Int) -> Void
    let onPassed: (Int) -> Void
    var stepTitles: [String] = []
    var celebration = 0
    var pipIdle = false
    /// Today's step is done and nothing more is offered.
    var doneToday = false
    /// Pip's question while the first day has something more to offer.
    var offer: String?
    var pipResting = false
    var floor: CGFloat = .infinity
    /// The event is today and its opening line is still to be said.
    var eventDay = false
    /// The free steps are done: the front platform is Camp 1 (mockup 34).
    var campLimit = false
    /// The plans were closed this week.
    var plansQuiet = false
    /// +1 when a step has just been started.
    var sendOff = 0
    /// They chose this step themselves yesterday.
    var picked = false
    @Environment(TrailTravel.self) private var travel: TrailTravel?

    private var pipMood: PipView.Mood {
        if eventDay || underWay { return .determined }
        if campLimit || progress.reachedSummit { return .celebrating }
        guard let today else { return .happy }
        return progress.pipState(today: today) == .returning && !startedToday ? .welcoming : .happy
    }

    var body: some View {
        ZStack {
            TrailScene(progress: progress, path: path, sparks: sparks, daysInARow: daysInARow, onStepsBehind: onStepsBehind, onNext: onNext, onCamp: onCamp, onPassed: onPassed, celebration: celebration, pipIdle: pipIdle, pipResting: pipResting, floor: floor,
                       doneToday: doneToday,
                       stepTitles: stepTitles, pipLine: pipMessage, pipMood: pipMood, campLimit: campLimit, sendOff: sendOff)
                .ignoresSafeArea()
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Trail")
        .accessibilityIdentifier("trailScene")
        .accessibilityValue(progress.reachedSummit ? "Summit reached"
            : "Step \(progress.completedCount + 1) of 60. \(progress.camps.filter { $0.reached && !$0.isSummit }.count) of 8 camps reached. \(pipMessage) \(daysInARowText(daysInARow) ?? "")")
        // The chips are part of this one element, so their buttons are actions here. Touching Pip
        // is only play, and the line under the title already opens the camps.
        .accessibilityActions {
            Button("Steps behind you", action: onStepsBehind)
            if !doneToday, !campLimit, progress.completedCount < 59 { Button("Look at the next step", action: onNext) }
        }
    }

    /// A step begun today: the welcome is over once you've started.
    private var startedToday: Bool { today != nil && progress.attempt?.dayOrdinal == today }

    private var underWay: Bool { startedToday && !campLimit && !doneToday }

    /// Just came here from another trail: Pip says where you left off.
    private var arrivalLine: String? {
        guard travel?.greets == path, !startedToday, !campLimit else { return nil }
        guard progress.completedCount > 0 else { return String(localized: "A new climb. Let's start small.") }
        guard let last = stepTitles[safe: progress.completedCount - 1],
              // The bubble is narrow: a very long word would break in the middle.
              last.split(separator: " ").allSatisfy({ $0.count <= 11 }) else { return nil }
        return String(localized: "Welcome back. Last time: \(last)")
    }

    private var pipMessage: String {
        guard let today else { return "One step at a time." }
        if eventDay { return String(localized: "You've practised this.") }
        if underWay { return String(localized: "Here we go!") }
        if let offer { return offer }
        if plansQuiet { return String(localized: "I'm here either way.") }
        if let arrivalLine, today != progress.completions.last?.dayOrdinal, !progress.reachedSummit { return arrivalLine }
        switch progress.pipState(today: today) {
        case .ready where picked && !startedToday: return String(localized: "You picked this one.")
        case .firstStep: return "Every climb starts somewhere."
        case .ready: return "Ready when you are."
        case .returning where startedToday: return "Ready when you are."
        case .returning: return String(localized: "Welcome back!")
        case .completed: return "One more step. Nice work."
        case .summit: return "Look how far you've come."
        }
    }
}

/// The trail as the final Climb mockup draws it (mockup 1), on its 390 × 844 design
/// canvas, scaled to the width and anchored to the bottom, so today's platform keeps
/// its place above the bottom bar on every iPhone. Taller screens get more sky.
struct TrailScene: View {
    let progress: PathProgress
    let path: Path
    var showsPip = true
    /// Steps done and brave moments; the chip opens the steps behind you.
    var sparks = 0
    var daysInARow = 0
    var onStepsBehind: () -> Void = {}
    /// The two chips on the trail: the step after today's, and a camp close by.
    var onNext: () -> Void = {}
    var onCamp: (Int) -> Void = { _ in }
    /// The front platform, at Camp 1's limit and at the summit.
    var onPassed: (Int) -> Void = { _ in }
    var celebration = 0
    var pipIdle = false
    /// Pip sleeps on the next stop until tomorrow (mockup 17).
    var pipResting = false
    /// Window y of the top of the bottom card. When the card is taller than the mockup's,
    /// the camera lifts the scene so Pip and today's stop are never covered (DESIGN.md 5).
    var floor: CGFloat = .infinity
    /// Today's step is already done: the front platform shows it finished.
    var doneToday = false
    /// Step titles in order, for the "Next" chip.
    var stepTitles: [String] = []
    /// Pip's line beside it, for example "Ready when you are."
    var pipLine: String?
    var pipMood: PipView.Mood = .happy
    var campLimit = false
    var sendOff = 0
    /// Pip's answer to a touch, in place of its usual line.
    @State private var said: String?
    /// What was touched on the trail and is saying its number.
    private enum Touched: Equatable { case stop(Int), flag }
    @State private var touched: Touched?
    @State private var touches = 0
    @State private var scenery = SceneryTouch()
    @Environment(TrailTravel.self) private var travel: TrailTravel?
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    /// At accessibility sizes the header and card take the room the trail's chips and bubble
    /// sit in, so they'd collide. Pip's line is still read by VoiceOver from the trail.
    private var largeText: Bool { dynamicTypeSize.isAccessibilitySize }
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private var pipMoment: PipMoment {
        if pipResting { return .resting }
        return switch pipMood {
        case .determined: .underWay
        case .celebrating: .proud
        default: .climbing
        }
    }

    private var frontDone: Bool { doneToday || progress.reachedSummit || campLimit }

    /// Path idea 3 (mockups 30–32): the land changes as you climb. Welcome keeps the classic sky.
    @Environment(\.colorScheme) private var colorScheme
    private enum Biome { case classic, foothills, forest, alpine }
    private var biome: Biome {
        guard showsPip else { return .classic }
        switch (front - 1) / 7 + 1 {
        case ...3: return .foothills
        case 4...6: return .forest
        default: return .alpine
        }
    }
    private var ridges: [Color] {
        switch biome {
        case .classic: [Palette.ridgeFar, Palette.ridgeMid, Palette.ridgeNear, Palette.slope]
        case .foothills: [Palette.hillFar, Palette.hillMid, Palette.hillNear, Palette.hillSlope]
        case .forest: [Palette.forestFar, Palette.forestMid, Palette.forestNear, Palette.forestSlope]
        case .alpine: [Palette.snowFar, Palette.snowMid, Palette.snowNear, Palette.snowSlope]
        }
    }
    /// One road arrival per new step: the road glides toward you once (path idea 1, mockup 29).
    @AppStorage("climb.arrivedStep") private var arrivedStep = ""
    @State private var glide: CGFloat = 0
    /// 0…1: how far the walked line has grown toward the next stop after today's step.
    @State private var walk: Double = 0
    /// The step on the front platform: today's, or the one just finished.
    private var front: Int { frontDone ? max(progress.completedCount, 1) : min(progress.completedCount + 1, 60) }
    /// The next camp after the front platform (camp k is step 7k), nil past camp 8.
    private var nextCamp: Int? { front / 7 + 1 <= 8 ? front / 7 + 1 : nil }
    private enum Slot { case near, middle, far }
    private var campSlot: Slot? {
        guard let camp = nextCamp else { return nil }
        switch camp * 7 - front {
        case 1: return .near
        case 2: return .middle
        default: return .far
        }
    }

    /// The stops ahead, far to near: the next camp's tent when it's further off, then two numbered ones.
    private var stops: [TrailStop] {
        var stops: [TrailStop] = []
        if campSlot == .far, let camp = nextCamp { stops.append(TrailStop(place: .far, number: camp * 7, tent: true)) }
        else { stops.append(TrailStop(place: .far, number: front + 3)) }
        stops.append(TrailStop(place: .middle, number: front + 2))
        stops.append(TrailStop(place: .near, number: front + 1))
        return stops.filter { $0.number <= 60 }
    }

    private func say(_ what: Touched) {
        touches += 1
        withAnimation(Motion.crossFade) { touched = what }
    }

    private var distanceToTop: String {
        switch 60 - progress.completedCount {
        case ...0: String(localized: "You made it.")
        case 1: String(localized: "1 step to the top")
        case let left: String(localized: "\(left) steps to the top")
        }
    }

    /// Beside whatever was touched, for a moment.
    private func trailLabel(_ text: String) -> some View {
        Text(text).typography(.caption).foregroundStyle(Palette.ink)
            .fixedSize()
            .padding(.horizontal, Inset.chip).padding(.vertical, Space.tight)
            .background(Palette.card, in: RoundedRectangle(cornerRadius: Metrics.iconTileRadius))
            .elevation(.raised)
            .dynamicTypeSize(.large)
            .allowsHitTesting(false)
            .transition(.opacity)
    }

    /// Clouds, stops and the flag: drawn apart, so each can answer a touch by itself.
    @ViewBuilder private func pieces(s: CGFloat, oy: CGFloat, flagClear: Bool) -> some View {
        TrailCloudView(puffs: [(70, 300, 38, 8), (90, 292, 18, 8)], s: s, oy: oy, touch: scenery)
        TrailCloudView(puffs: [(338, 320, 30, 7), (352, 314, 14, 6)], s: s, oy: oy, touch: scenery)
        if flagClear {
            TrailFlagView(s: s, lit: touched == .flag) { say(.flag) }
                .position(x: 200 * s, y: oy + 156 * s)
        }
        ForEach(stops, id: \.place) { stop in
            TrailStopView(stop: stop, s: s, lit: touched == .stop(stop.number)) {
                if stop.isCamp { onCamp(stop.number / 7) } else { say(.stop(stop.number)) }
            }
            .position(x: stop.centre.x * s, y: oy + stop.centre.y * s)
        }
        // On an ordinary day Pip has moved on, and the card covers this platform.
        if campLimit || progress.reachedSummit {
            Button { onPassed(front) } label: { Color.clear.frame(width: 128 * s, height: max(Metrics.minTapTarget, 46 * s)) }
                .buttonStyle(DonePlatformStyle())
                .accessibilityIdentifier("trail.done")
                .position(x: 220 * s, y: oy + 606 * s)
        }
    }

    var body: some View {
        GeometryReader { geometry in
            let s = geometry.size.width / 390
            let oy = geometry.size.height - 844 * s
            let ahead = showsPip && frontDone && front < 60 && !campLimit
            let feet = geometry.frame(in: .global).minY + oy + (ahead ? (pipResting ? 504 : 472) : 612) * s
            let lift = floor.isFinite ? max(0, feet + Space.beside - floor) : 0
            // The walked line stops under the bottom card, so it never shines through the tab bar.
            let flagClear = geometry.frame(in: .global).minY + oy + 138 * s - lift >= 112
            let walkedEnd = floor.isFinite ? floor - geometry.frame(in: .global).minY + lift + Space.beside : .infinity
            ZStack(alignment: .topLeading) {
                // Drawn taller than the screen so a lifted scene never shows an edge.
                Canvas { context, size in draw(context, size: size, s: s, oy: oy, lift: lift, walkedEnd: walkedEnd) }
                    .frame(width: geometry.size.width, height: geometry.size.height + 400 * s)
                    .contentShape(Rectangle())
                    // A Button can't say where it was touched, and the ripple is only play.
                    .gesture(SpatialTapGesture().onEnded { scenery = SceneryTouch(point: $0.location, count: scenery.count + 1) }) // design-lint: ignore -- needs the touch's place
                pieces(s: s, oy: oy, flagClear: flagClear)
                SceneryRipple(touch: scenery)
                if ahead {
                    // The path draws itself: from today's platform toward where Pip lands.
                    WalkedSegment(progress: walk, s: s, oy: oy)
                        .stroke(Palette.fill(for: path), style: StrokeStyle(lineWidth: 5.5 * s, lineCap: .round))
                        .frame(width: geometry.size.width, height: geometry.size.height + 400 * s)
                        .allowsHitTesting(false)
                        .accessibilityHidden(true)
                }
                // At most one stop chip at a time: the camp chip only when the camp is one or two
                // stops away, and then it replaces the Next chip if both would name the same stop.
                if showsPip, !frontDone, !largeText, let camp = nextCamp, let slot = campSlot, slot != .far {
                    let anchor: (CGFloat, CGFloat) = switch slot {
                    // Where the Next chip would be: beside its platform it hid behind Pip.
                    case .near: (18, 488)
                    case .middle: (176, 418)
                    case .far: (198, 356)
                    }
                    Button { onCamp(camp) } label: {
                        Text("Camp \(camp) · Step \(camp * 7)")
                            .typography(.caption)
                            .foregroundStyle(Palette.goldText)
                            .padding(.horizontal, Space.close).padding(.vertical, Space.tight)
                            .background(Palette.card.opacity(0.94), in: RoundedRectangle(cornerRadius: Metrics.labelRadius))
                            // A 44 pt tap area around the small chip.
                            .padding(.vertical, Space.beside)
                    }
                    .buttonStyle(PressableButtonStyle())
                    .dynamicTypeSize(.large)
                    .offset(x: anchor.0 * s, y: oy + anchor.1 * s - Space.beside)
                }
                if showsPip, sparks > 0 {
                    Button(action: onStepsBehind) {
                    HStack(spacing: Space.close) {
                        SparkleShape().fill(Palette.gold).frame(width: 13, height: 13)
                        // Two short lines: side by side they would cover Pip's platform.
                        VStack(alignment: .leading, spacing: 0) {
                        // The count ticks over when a step is finished (native numeric text, no library).
                        Text(sparks == 1 ? "1 spark" : "\(sparks) sparks")
                            .typography(.caption).foregroundStyle(Palette.goldText)
                            .contentTransition(reduceMotion ? .opacity : .numericText(value: Double(sparks)))
                            .animation(Motion.change(reduceMotion), value: sparks)
                        // Quiet on purpose: it appears from the second day and is just absent after a gap.
                        if let days = daysInARowText(daysInARow) {
                            Text(days).typography(.caption).foregroundStyle(Palette.inkSecondary)
                        }
                        }
                    }
                    .padding(.horizontal, Inset.chip).padding(.vertical, Space.tight)
                    .background(Palette.card.opacity(0.94), in: RoundedRectangle(cornerRadius: Metrics.iconTileRadius))
                    .elevation(.raised)
                    // A 44 pt tap area around the small chip.
                    .padding(.vertical, Space.close)
                    .contentShape(Rectangle())
                    }
                    .buttonStyle(PressableButtonStyle())
                    .dynamicTypeSize(.large)
                    // Just above whichever bottom card is showing, never under it. Once today's step is
                    // done Pip rests on the left of the trail, so the chip moves to the open right side.
                    .offset(x: (ahead ? 222 : 18) * s, y: min(oy + 600 * s, (floor.isFinite ? floor - geometry.frame(in: .global).minY + lift : .infinity) - (daysInARow >= 2 ? 60 : 44)) - Space.close)
                }
                if !frontDone, !largeText, front < 60, stepTitles.indices.contains(front), !(showsPip && campSlot == .near) {
                    let nextTitle = stepTitles[front]
                    Button(action: onNext) {
                    VStack(alignment: .leading, spacing: 0) {
                        Text("Next · Step \(front + 1)")
                            .typography(.caption).textCase(.uppercase)
                            .foregroundStyle(Palette.inkSecondary)
                        // Two lines, so a title never stops mid-word ("Ask a Simple Que…").
                        Text(nextTitle).typography(.caption).foregroundStyle(Palette.ink).lineLimit(2)
                            .minimumScaleFactor(0.8)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    .padding(.horizontal, Space.close).padding(.vertical, Space.tight)
                    // Ends where the next platform begins.
                    .frame(maxWidth: 112 * s, alignment: .leading)
                    .background(Palette.card, in: RoundedRectangle(cornerRadius: Metrics.iconTileRadius))
                    .elevation(.raised)
                    }
                    .buttonStyle(PressableButtonStyle())
                    .dynamicTypeSize(.large)
                    .offset(x: 18 * s, y: oy + 474 * s)
                }
                if showsPip {
                    // Once today's step is done, Pip hops forward to the next stop, above the
                    // completion card (mockup 3), and stays a little smaller with the distance.
                    // Leaping toward the next stop after Done's card (mockup 3), resting on it after (mockup 17).
                    // Pip grows with every finished step, but gently here: its raised hand must stay clear of the bubble.
                    let grown = 1 + (CGFloat(progress.pipScale) - 1) * 0.4
                    let k = (ahead ? (pipResting ? 1.3 : 1.6) : campLimit ? 1.75 : 1.95) * grown
                    let flying = travel?.hidesPip ?? false
                    let stand: (CGFloat, CGFloat) = ahead ? (pipResting ? (160, 498) : (176, 470)) : campLimit ? (196, 598) : (220, 598)
                    TouchPip(size: 68 * k * s, mood: pipResting ? .resting : pipMood, part: .whole, idle: pipIdle, moment: pipMoment) { said = $0 }
                        .pipHop(trigger: reduceMotion ? 0 : celebration, size: 68 * k * s)
                        // A step has begun: three quick strides onto the platform.
                        .keyframeAnimator(initialValue: Run(), trigger: reduceMotion ? 0 : sendOff) { pip, run in
                            pip.offset(x: run.x * s, y: run.lift * s)
                        } keyframes: { _ in
                            KeyframeTrack(\.x) {
                                MoveKeyframe(-64)
                                CubicKeyframe(0, duration: 0.84)
                            }
                            KeyframeTrack(\.lift) {
                                SpringKeyframe(-12, duration: 0.14)
                                SpringKeyframe(0, duration: 0.14)
                                SpringKeyframe(-12, duration: 0.14)
                                SpringKeyframe(0, duration: 0.14)
                                SpringKeyframe(-12, duration: 0.14)
                                SpringKeyframe(0, duration: 0.14)
                            }
                        }
                        .background { SparkBurst(trigger: reduceMotion ? 0 : sendOff, size: 100 * s, delay: 0.6, reach: 1.4) }
                        // On the way from another trail, Pip is drawn by `TrailTravelView` and lands here.
                        .opacity(flying ? 0 : 1)
                        .background { SparkBurst(trigger: reduceMotion ? 0 : celebration, size: 120 * s, reach: 1.7) }
                        // Wider, so the landing shows around Pip, and at once.
                        .background { SparkBurst(trigger: reduceMotion ? 0 : travel?.landings ?? 0, size: 230 * s, delay: 0.02) }
                        .onGeometryChange(for: CGRect.self) { $0.frame(in: .global) } action: { travel?.pipSpot = $0 }
                        .position(x: stand.0 * s, y: oy + (stand.1 - 26 * k) * s)
                        .animation(reduceMotion ? nil : Motion.celebrate, value: ahead)
                        .allowsHitTesting(!flying)
                    // Its usual line is only for a step still to do; an answer to a touch shows anywhere.
                    if let line = said ?? (frontDone ? nil : pipLine), !largeText, !flying {
                        PipSays(text: line)
                            .frame(width: PipSays.width * s)
                            .offset(x: (ahead ? 222 : 280) * s, y: oy + (ahead ? 376 : 486) * s)
                            .allowsHitTesting(false)
                    }
                }
                if !largeText {
                    if case .stop(let number) = touched, let stop = stops.first(where: { $0.number == number }) {
                        trailLabel(String(localized: "Step \(number)"))
                            .offset(x: (stop.centre.x + (stop.place == .near ? 38 : 28)) * s, y: oy + (stop.centre.y - 13) * s)
                    } else if touched == .flag {
                        trailLabel(distanceToTop).offset(x: 224 * s, y: oy + 143 * s)
                    }
                }
            }
            // Without Pip (the welcome page) the trail is only a picture.
            .allowsHitTesting(showsPip)
            .haptic(.press, trigger: scenery.count)
            .task(id: touches) {
                guard touched != nil else { return }
                do { try await Task.sleep(for: .seconds(Motion.trailLabel)) } catch { return }
                withAnimation(Motion.crossFade) { touched = nil }
            }
            .onChange(of: front) { _, _ in touched = nil }
            .offset(y: -lift - glide * s)
            .scaleEffect(1 - glide / 1400, anchor: .bottom)
            .animation(reduceMotion ? nil : Motion.camera, value: lift)
            .onAppear { arrive(); walk = frontDone ? 1 : 0 }
            .onChange(of: front) { _, _ in arrive() }
            // While the completion card is up it covers this stretch, so the line grows when the
            // card closes and Pip settles at the next stop. Reduce Motion shows it finished.
            .onChange(of: frontDone) { _, done in walk = done && (pipResting || reduceMotion) ? 1 : 0 }
            .onChange(of: pipResting) { _, resting in
                guard resting, frontDone else { return }
                guard !reduceMotion, walk < 1 else { walk = 1; return }
                // After the finishing page has slid away.
                withAnimation(Motion.walk.delay(0.35)) { walk = 1 }
            }
        }
    }

    /// The first time a new step is today's, the road starts further back and glides toward
    /// you, so the new stop comes to the front (path idea 1). Once per step; none under Reduce Motion.
    private func arrive() {
        guard showsPip, !frontDone else { return }
        let key = "\(path.rawValue)-\(front)"
        guard arrivedStep != key else { return }
        let firstVisit = arrivedStep.isEmpty || progress.completedCount == 0
        arrivedStep = key
        // Coming from another trail is already a move; a second one on top would fight it.
        guard !reduceMotion, !firstVisit, travel?.isMoving != true else { return }
        glide = -110
        withAnimation(Motion.glide) { glide = 0 }
    }

    /// Path idea 3: what grows beside the trail at each altitude.
    private func drawBiome(_ context: GraphicsContext, ellipse: (CGFloat, CGFloat, CGFloat, CGFloat) -> SwiftUI.Path,
                           svg: (String) -> SwiftUI.Path, pt: (CGFloat, CGFloat) -> CGPoint, s: CGFloat) {
        switch biome {
        case .classic: break
        case .foothills:
            for (x, y, r) in [(40, 560, 18), (62, 548, 12), (350, 575, 20), (330, 590, 12), (30, 700, 24), (365, 690, 22)] as [(CGFloat, CGFloat, CGFloat)] {
                context.fill(ellipse(x, y, r, r * 0.55), with: .color(Palette.hillBush.opacity(0.75)))
            }
            for (x, y, warm) in [(52, 640, true), (70, 660, false), (338, 650, true), (352, 630, false), (40, 760, true), (360, 770, false)] as [(CGFloat, CGFloat, Bool)] {
                context.fill(ellipse(x, y, 2.2, 2.2), with: .color(warm ? Palette.pipGlow : Palette.cloud))
            }
        case .forest:
            context.fill(ellipse(310, 420, 56, 9), with: .color(Palette.lake))
            context.fill(ellipse(300, 418, 26, 3), with: .color(Palette.cloud.opacity(0.7)))
            for (x, y, h) in [(28, 560, 46), (58, 580, 38), (40, 620, 52), (350, 560, 44), (372, 600, 50), (330, 610, 36),
                              (20, 720, 64), (370, 720, 60), (300, 470, 22), (90, 470, 20)] as [(CGFloat, CGFloat, CGFloat)] {
                let w = h * 0.55
                context.fill(svg("M\(x) \(y - h) L\(x + w / 2) \(y - h * 0.35) L\(x + w * 0.3) \(y - h * 0.35) L\(x + w * 0.6) \(y) L\(x - w * 0.6) \(y) L\(x - w * 0.3) \(y - h * 0.35) L\(x - w / 2) \(y - h * 0.35)Z"),
                             with: .color(Palette.pine))
                context.fill(svg("M\(x) \(y - h) L\(x - w / 2) \(y - h * 0.35) L\(x - w * 0.3) \(y - h * 0.35) L\(x - w * 0.6) \(y) L\(x) \(y)Z"),
                             with: .color(Palette.pineLight.opacity(0.55)))
            }
        case .alpine:
            for (x, y, rx, ry) in [(40, 560, 30, 7), (350, 580, 34, 8), (60, 700, 40, 9), (345, 720, 44, 10), (110, 420, 22, 4), (280, 430, 26, 5)] as [(CGFloat, CGFloat, CGFloat, CGFloat)] {
                context.fill(ellipse(x, y, rx, ry), with: .color(Palette.cloud.opacity(0.9)))
            }
            context.fill(svg("M150 245 L120 300 L180 300Z M262 250 L240 290 L290 290Z"), with: .color(Palette.cloud.opacity(0.85)))
        }
    }

    // MARK: Drawing

    private func draw(_ context: GraphicsContext, size: CGSize, s: CGFloat, oy: CGFloat, lift: CGFloat, walkedEnd: CGFloat) {
        func pt(_ x: CGFloat, _ y: CGFloat) -> CGPoint { CGPoint(x: x * s, y: oy + y * s) }
        func svg(_ d: String, dy: CGFloat = 0) -> SwiftUI.Path {
            var shape = SwiftUI.Path()
            var numbers: [CGFloat] = []
            var command: Character = "M"
            var token = ""
            func flush() { if let v = Double(token) { numbers.append(CGFloat(v)) }; token = "" }
            func apply() {
                switch command {
                case "M": if numbers.count >= 2 { shape.move(to: pt(numbers[0], numbers[1] + dy)) }
                case "L": if numbers.count >= 2 { shape.addLine(to: pt(numbers[0], numbers[1] + dy)) }
                case "C":
                    var i = 0
                    while i + 5 < numbers.count {
                        shape.addCurve(to: pt(numbers[i + 4], numbers[i + 5] + dy),
                                       control1: pt(numbers[i], numbers[i + 1] + dy),
                                       control2: pt(numbers[i + 2], numbers[i + 3] + dy))
                        i += 6
                    }
                case "Z", "z": shape.closeSubpath()
                default: break
                }
                numbers = []
            }
            for character in d {
                if "MLCZz".contains(character) { flush(); apply(); command = character }
                else if character == " " || character == "," { flush() }
                else if character == "-" && !token.isEmpty { flush(); token = "-" }
                else { token.append(character) }
            }
            flush(); apply()
            return shape
        }
        func ellipse(_ x: CGFloat, _ y: CGFloat, _ rx: CGFloat, _ ry: CGFloat) -> SwiftUI.Path {
            SwiftUI.Path(ellipseIn: CGRect(x: (x - rx) * s, y: oy + (y - ry) * s, width: rx * 2 * s, height: ry * 2 * s))
        }
        func rect(_ x: CGFloat, _ y: CGFloat, _ w: CGFloat, _ h: CGFloat) -> SwiftUI.Path {
            SwiftUI.Path(CGRect(x: x * s, y: oy + y * s, width: w * s, height: h * s))
        }
        func vertical(_ y0: CGFloat, _ y1: CGFloat, _ stops: [Gradient.Stop]) -> GraphicsContext.Shading {
            .linearGradient(Gradient(stops: stops), startPoint: pt(0, y0), endPoint: pt(0, y1))
        }
        let full = SwiftUI.Path(CGRect(origin: .zero, size: size))
        let night = colorScheme == .dark

        // Sky, sun and three ridges with haze between them.
        context.fill(full, with: .linearGradient(Gradient(colors: [Palette.skyTop, Palette.skyBottom]),
                                                 startPoint: .zero, endPoint: pt(0, 844)))
        if night { NightSky.draw(in: context, origin: pt(0, 0), scale: s) }
        // The sun, and at night the moon in the same place with a softer glow.
        let glow = night ? 0.4 : 1
        context.fill(ellipse(292, 200, 90, 90), with: .radialGradient(
            Gradient(stops: [.init(color: Palette.sunGlow.opacity(glow), location: 0), .init(color: Palette.sunGlow.opacity(0.7 * glow), location: 0.45),
                             .init(color: Palette.sunGlow.opacity(0), location: 1)]),
            center: pt(292, 200), startRadius: 0, endRadius: 90 * s))
        if night { context.fill(ellipse(292, 200, 24, 24), with: .color(Palette.sun)) }
        context.fill(svg("M-20 300 L40 262 L80 278 L130 240 L170 256 L210 226 L262 250 L320 220 L410 262 L410 380 L-20 380Z"),
                     with: .color(ridges[0]))
        context.fill(svg("M-20 340 L40 290 L95 312 L150 245 L200 168 L252 236 L300 262 L352 232 L410 286 L410 400 L-20 400Z"),
                     with: .color(ridges[1]))
        context.fill(svg("M200 168 L184 196 L193 191 L200 202 L208 190 L217 196Z M150 245 L141 260 L147 257 L152 263 L157 256Z"),
                     with: .color(Palette.snow))
        let haze = [Gradient.Stop(color: Palette.haze.opacity(0), location: 0), .init(color: Palette.haze.opacity(0.75), location: 1)]
        context.fill(rect(0, 230, 390, 170), with: vertical(230, 400, haze))
        context.fill(svg("M-20 392 L60 338 L140 366 L200 330 L262 356 L332 326 L410 366 L410 1300 L-20 1300Z"),
                     with: .color(ridges[2]))
        var hazy = context
        hazy.opacity = 0.6
        hazy.fill(rect(0, 330, 390, 120), with: vertical(330, 450, haze))
        context.fill(svg("M-20 1300 L-20 438 C40 428 100 452 140 488 C118 600 92 720 50 900 L40 1300Z"), with: .color(ridges[3]))
        context.fill(svg("M410 1300 L410 446 C350 436 290 462 252 490 C300 590 340 720 370 900 L380 1300Z"), with: .color(ridges[3]))
        // A tall card lifts the whole picture, so the moon and the snow slide under the title.
        // At night both are as light as its words, so sky settles over them there.
        if night, lift > 0 {
            let cover = min(1, lift / (60 * s)) * 0.88
            let end = lift + 165 * s
            context.fill(SwiftUI.Path(CGRect(x: 0, y: 0, width: size.width, height: end)), with: .linearGradient(
                Gradient(stops: [.init(color: Palette.skyTop.opacity(cover), location: 0), .init(color: Palette.skyTop.opacity(cover), location: 0.6),
                                 .init(color: Palette.skyTop.opacity(0), location: 1)]),
                startPoint: CGPoint(x: 0, y: lift), endPoint: CGPoint(x: 0, y: end)))
        }
        drawBiome(context, ellipse: ellipse, svg: { svg($0) }, pt: pt, s: s)
        // The road: curb, surface, the walked part and today's warm light.
        let road = "M80 1300 L80 900 C92.5 825.0 142.0 741.7 155 700 C168.0 658.3 163.8 633.3 158 600 C152.2 566.7 125.7 528.3 120 500 C114.3 471.7 117.5 451.7 124 430 C130.5 408.3 148.7 388.3 159 370 C169.3 351.7 180.0 334.2 186 320 C192.0 305.8 193.0 298.3 195 285 C197.0 271.7 197.5 247.5 198 240 L202 240 C202.5 247.5 204.7 271.7 205 285 C205.3 298.3 206.3 305.8 204 320 C201.7 334.2 195.7 351.7 191 370 C186.3 388.3 174.5 408.3 176 430 C177.5 451.7 182.3 471.7 200 500 C217.7 528.3 261.2 566.7 282 600 C302.8 633.3 318.7 658.3 325 700 C331.3 741.7 320.8 825.0 330 900 L330 1300 Z"
        context.fill(svg(road, dy: 7), with: .color(Palette.roadCurb))
        let surface = svg(road)
        context.fill(surface, with: vertical(900, 240, [.init(color: Palette.road, location: 0), .init(color: Palette.roadMid, location: 0.6),
                                                     .init(color: Palette.roadFar, location: 1)]))
        context.drawLayer { layer in
            layer.clip(to: surface)
            layer.fill(rect(0, 600, 390, 700), with: .color(Palette.fill(for: path).opacity(0.07)))
            if !frontDone {
                layer.translateBy(x: 220 * s, y: oy + 606 * s)
                layer.scaleBy(x: 1, y: 58.0 / 150.0)
                layer.fill(SwiftUI.Path(ellipseIn: CGRect(x: -150 * s, y: -150 * s, width: 300 * s, height: 300 * s)),
                           with: .radialGradient(Gradient(colors: [Palette.pipGlow.opacity(0.55), Palette.pipGlow.opacity(0)]),
                                                 center: .zero, startRadius: 0, endRadius: 150 * s))
            }
        }

        // Marker posts in perspective along both edges.
        let posts: [(CGFloat, CGFloat, CGFloat)] = [(147, 700, 24), (333, 700, 24), (150, 600, 18), (290, 600, 18), (113, 500, 12),
            (207, 500, 12), (118, 430, 9), (182, 430, 9), (155, 370, 6), (195, 370, 6), (183, 320, 4), (207, 320, 4)]
        for (x, y, h) in posts {
            let width = max(1.4, h / 7)
            var post = SwiftUI.Path(); post.move(to: pt(x, y)); post.addLine(to: pt(x, y - h))
            context.stroke(post, with: .color(Palette.trailPost), style: StrokeStyle(lineWidth: width * s, lineCap: .round))
            context.fill(ellipse(x, y - h, width * 0.9, width * 0.9), with: .color(Palette.gold))
        }

        // Walked (path colour) behind, the way ahead dotted.
        if progress.completedCount > 0 {
            var context = context
            if walkedEnd.isFinite {
                context.clip(to: SwiftUI.Path(CGRect(x: 0, y: 0, width: size.width, height: max(0, walkedEnd))))
            }
            context.stroke(svg("M200 1300 L200 900 C206.7 825.0 236.7 741.7 240 700 C243.3 658.3 223.3 616.7 220 600"),
                           with: .color(Palette.fill(for: path)), style: StrokeStyle(lineWidth: 7 * s, lineCap: .round))
            // Path idea 2: a gold spark for each step behind you, nearest first (mockups 28–32).
            let marks: [(CGFloat, CGFloat)] = [(228, 632), (239, 668), (236, 724), (229, 790), (221, 860)]
            for (index, mark) in marks.prefix(min(progress.completedCount, marks.count)).enumerated() {
                let k = (1 - CGFloat(index) * 0.1) * s
                context.fill(ellipse(mark.0, mark.1, 11 * k / s, 11 * k / s), with: .color(Palette.pipGlow.opacity(0.35)))
                var spark = SwiftUI.Path()
                let c = pt(mark.0, mark.1), r = 7 * k, w = 1.4 * k
                spark.move(to: CGPoint(x: c.x, y: c.y - r))
                spark.addQuadCurve(to: CGPoint(x: c.x + r, y: c.y), control: CGPoint(x: c.x + w, y: c.y - w))
                spark.addQuadCurve(to: CGPoint(x: c.x, y: c.y + r), control: CGPoint(x: c.x + w, y: c.y + w))
                spark.addQuadCurve(to: CGPoint(x: c.x - r, y: c.y), control: CGPoint(x: c.x - w, y: c.y + w))
                spark.addQuadCurve(to: CGPoint(x: c.x, y: c.y - r), control: CGPoint(x: c.x - w, y: c.y - w))
                context.fill(spark, with: .color(Palette.gold))
                context.stroke(spark, with: .color(Palette.goldTint), lineWidth: 1.2 * k)
            }
        }
        if front < 60 {
            context.stroke(svg("M220 600 C210.0 583.3 171.7 528.3 160 500 C148.3 471.7 147.5 451.7 150 430 C152.5 408.3 167.5 388.3 175 370 C182.5 351.7 190.8 334.2 195 320 C199.2 305.8 199.2 298.3 200 285"),
                           with: .color(Palette.disabledMark), style: StrokeStyle(lineWidth: 2.5 * s, lineCap: .round, dash: [1 * s, 8 * s]))
            context.fill(svg("M196 285 L200 277 L204 285Z"), with: .color(Palette.gold))
            context.fill(ellipse(195, 320, 6, 2), with: .color(Palette.stopSide))
        }

        // Today's platform: gold and glowing, or in the path colour with a check once done.
        if frontDone {
            context.fill(rect(162, 600, 116, 12), with: .color(Palette.actionDeep(for: path)))
            context.fill(ellipse(220, 612, 58, 16), with: .color(Palette.actionDeep(for: path)))
            context.fill(ellipse(220, 600, 58, 16), with: .color(Palette.fill(for: path)))
            context.fill(ellipse(220, 598, 44, 11), with: .color(Palette.snow.opacity(0.18)))
        } else {
            context.fill(ellipse(220, 604, 74, 21), with: .color(Palette.pipGlow.opacity(0.5)))
            context.fill(rect(162, 600, 116, 12), with: .color(Palette.platformSide))
            context.fill(ellipse(220, 612, 58, 16), with: .color(Palette.platformSide))
            context.fill(ellipse(220, 600, 58, 16), with: .color(Palette.gold))
            context.fill(ellipse(220, 598, 44, 11), with: .color(Palette.pipGlow))
            var rim = SwiftUI.Path(); rim.move(to: pt(180, 595)); rim.addQuadCurve(to: pt(250, 590), control: pt(210, 584))
            context.stroke(rim, with: .color(Palette.pipLight.opacity(0.8)), lineWidth: 2 * s)
            context.fill(ellipse(220, 600, 22, 5), with: .color(Palette.platformShadow.opacity(0.28)))
        }
        if campLimit {
            // Camp 1's tent on the front platform (mockup 34).
            let tent = svg("M232 598 L250 564 L268 598Z")
            context.fill(tent, with: .color(Palette.gold))
            context.stroke(tent, with: .color(Palette.tentLine), style: StrokeStyle(lineWidth: 2 * s, lineJoin: .round))
            var flagPole = SwiftUI.Path(); flagPole.move(to: pt(250, 564)); flagPole.addLine(to: pt(250, 546))
            context.stroke(flagPole, with: .color(Palette.goldText), style: StrokeStyle(lineWidth: 2 * s, lineCap: .round))
            context.fill(svg("M250 546 L261 550 L250 554Z"), with: .color(Palette.ember))
        }
    }
}

private struct AllStepsList: View {
    let model: AppModel
    let profile: Profile
    @State private var expanded: Int?
    private struct Memory: Identifiable { let id: Int }
    @State private var memory: Memory?
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    private var progress: PathProgress { profile.progress(for: profile.selectedPath) }
    private var openCamp: Int { expanded ?? progress.currentCamp }

    var body: some View {
        VStack(alignment: .leading, spacing: Space.peer) {
            ForEach(progress.camps) { camp in
                VStack(alignment: .leading, spacing: Space.beside) {
                    Button {
                        withAnimation(reduceMotion ? nil : Motion.smooth) {
                            expanded = openCamp == camp.number ? 0 : camp.number
                        }
                    } label: {
                        HStack {
                            BrandGlyph(kind: camp.isSummit ? .summit : .camp)
                            VStack(alignment: .leading, spacing: Space.tight) {
                                Text(camp.isSummit ? "Summit" : "Camp \(camp.number)")
                                    .typography(.cardTitle)
                                Text(model.curriculum?.campName(path: profile.selectedPath, number: camp.number) ?? "Steps \(camp.firstStep)–\(camp.lastStep)")
                                    .typography(.caption)
                                Text(camp.reached ? "Reached" : camp.number == progress.currentCamp ? "Current section · \(camp.completedSteps) of \(camp.lastStep - camp.firstStep + 1) steps" : "Ahead")
                                    .typography(.caption)
                            }
                            Spacer()
                            Image(systemName: openCamp == camp.number ? "chevron.up" : "chevron.down")
                                .accessibilityHidden(true)
                        }
                        .frame(minHeight: Metrics.minTapTarget)
                        .foregroundStyle(Palette.ink)
                    }
                    .buttonStyle(PressableButtonStyle())
                    .accessibilityValue(openCamp == camp.number ? "Expanded" : "Collapsed")
                    if openCamp == camp.number {
                        ForEach(camp.firstStep...camp.lastStep, id: \.self) { step in
                            stepRow(step)
                        }
                    }
                }
                .padding(Inset.card)
                .background(camp.reached ? Palette.goldTint : Palette.card,
                            in: RoundedRectangle(cornerRadius: Metrics.cardRadius))
            }
        }
        .sheet(item: $memory) { StepMemoryView(model: model, path: profile.selectedPath, step: $0.id) }
    }

    /// A finished step opens what you kept from it.
    @ViewBuilder private func stepRow(_ step: Int) -> some View {
        if step <= progress.completedCount {
            Button { memory = Memory(id: step) } label: { stepLabel(step) }
                .buttonStyle(PressableButtonStyle())
                .accessibilityHint("Shows what you kept from this step")
        } else {
            stepLabel(step)
        }
    }

    private func stepLabel(_ step: Int) -> some View {
        let done = step <= progress.completedCount
        let current = step == progress.completedCount + 1
        let title = model.curriculum?.resolved(profile: profile, path: profile.selectedPath, day: step)?.title ?? "Step \(step)"
        return HStack(alignment: .top, spacing: Space.beside) {
            Image(systemName: done ? "checkmark.circle.fill" : current ? "circle.inset.filled" : "circle")
                .foregroundStyle(done ? Palette.accent(for: profile.selectedPath) : Palette.inkSecondary)
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: Space.tight) {
                Text("\(step). \(title)").typography(.body)
                Text(done ? "Completed" : current ? "Next step" : "Ahead").typography(.caption)
                    .foregroundStyle(Palette.inkSecondary)
            }
            .foregroundStyle(Palette.ink)
            .multilineTextAlignment(.leading)
            Spacer()
            if done {
                Image(systemName: "chevron.right").font(.footnote.weight(.bold)).foregroundStyle(Palette.disabledMark)
                    .accessibilityHidden(true)
            }
        }
        .frame(minHeight: done ? Metrics.minTapTarget : nil)
        .contentShape(Rectangle())
        .accessibilityElement(children: .combine)
    }
}

/// Pip's three strides onto a step just begun.
private struct Run {
    var x: CGFloat = 0
    var lift: CGFloat = 0
}

/// Eight small gold sparks that fly out from Pip once, then fade (DESIGN.md 8.3).
/// Camps get the bigger fireworks; a daily step gets only this.
struct SparkBurst: View {
    let trigger: Int
    let size: CGFloat
    /// Until Pip is off the ground, when a step is done.
    var delay: Double = 0.24
    var particles = Motion.sparkCount
    /// How far the sparks fly, as a share of half the size. More than 1 clears a Pip of that size.
    var reach: CGFloat = 1
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    var body: some View {
        ZStack {
            if scenePhase == .active && !reduceMotion && !ProcessInfo.processInfo.isLowPowerModeEnabled {
                ForEach(0..<particles, id: \.self) { index in
                    let angle = Angle.degrees(Double(index) * 360 / Double(max(1, particles)) - 90)
                    SparkleShape()
                        .fill(Palette.gold)
                        .frame(width: size * (index.isMultiple(of: 2) ? 0.14 : 0.09),
                               height: size * (index.isMultiple(of: 2) ? 0.14 : 0.09))
                        .keyframeAnimator(initialValue: CGFloat(0), trigger: trigger) { spark, t in
                            spark
                                .offset(x: CGFloat(cos(angle.radians)) * size * 0.5 * reach * t, y: CGFloat(sin(angle.radians)) * size * 0.5 * reach * t)
                                .scaleEffect(t == 0 ? CGFloat(0) : CGFloat(1.2) - t * 0.6)
                                // Bright until almost there: it slows down at the end, so an even fade was over too soon.
                                .opacity(t == 0 || t >= 1 ? 0 : 1 - Double(pow(t, 6)))
                        } keyframes: { _ in
                            KeyframeTrack {
                                LinearKeyframe(0, duration: delay)
                                SpringKeyframe(1, duration: 1.0)
                            }
                        }
                }
            }
        }
        .frame(width: size, height: size)
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}

/// A look at the step after today's, from its chip on the trail (board 278). It can be read, not started.
private struct NextStepTray: View {
    let step: Challenge
    let number: Int
    let path: Path
    let needsPlan: Bool
    let onClose: () -> Void
    let onAllSteps: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: Space.peer) {
            VStack(alignment: .leading, spacing: Space.close) {
                Text("Step \(number) · Comes next").typography(.caption).textCase(.uppercase).tracking(0.5)
                    .foregroundStyle(Palette.goldText)
                Text(step.title).typography(.display).accessibilityAddTraits(.isHeader)
                    .accessibilityIdentifier("next.title")
                Text(step.description).typography(.body).foregroundStyle(Palette.inkSecondary)
            }
            Text(needsPlan ? "It opens with BoldShift Pro." : "It opens after step \(number - 1).")
                .typography(.label)
                .padding(Inset.button)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(Palette.goldTint, in: RoundedRectangle(cornerRadius: Metrics.chipCardRadius))
            VStack(spacing: Space.close) {
                Button("Got it", action: onClose).buttonStyle(PrimaryFillStyle(path: path))
                QuietButton(title: "All 60 steps", action: onAllSteps)
            }
        }
        .fixedSize(horizontal: false, vertical: true)
    }
}

/// Camp guide and preview (mockups 18 and 27): pick a camp, see its seven steps (done,
/// today, still to come) and what helps. Upcoming steps are a preview; they open as you climb.
private struct CampGuide: View {
    let progress: PathProgress
    let path: Path
    let initial: Int
    let names: [String]
    let titles: [String]
    /// Set only while the later camps need Pro.
    var onPlans: (() -> Void)?
    var flags: [CampFlag] = []
    let onFlag: (Int) -> Void
    let onAllSteps: () -> Void
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @Environment(\.dismiss) private var dismiss
    @State private var camp = 1

    /// What helps depends on the path: a nod is no use to someone practising a talk.
    private var tips: [(String, String)] {
        let worked = String(localized: "Afterwards, note one thing that worked, not how well you did.")
        return switch path {
        case .social: [
            (String(localized: "Small counts"), String(localized: "A nod or a glance is a real step. You don't have to talk to finish one.")),
            (String(localized: "Pick the moment"), String(localized: "Choose a setting that feels safe and ordinary, like a shop or a queue.")),
            (String(localized: "Notice, don't judge"), String(localized: "Afterwards, note one thing you noticed, not how well you did.")),
        ]
        case .speaking: [
            (String(localized: "One sentence is enough"), String(localized: "Say, sign or write one clear thought. You don't need an audience.")),
            (String(localized: "Start somewhere quiet"), String(localized: "A room on your own is a good first stage. Recording yourself is optional.")),
            (String(localized: "Notice, don't judge"), worked),
        ]
        case .assertiveness: [
            (String(localized: "Small choices count"), String(localized: "Picking a drink or a seat is a real step. It doesn't have to be a big moment.")),
            (String(localized: "Keep the stakes low"), String(localized: "Start with someone you feel safe with, or practise privately first.")),
            (String(localized: "Notice, don't judge"), worked),
        ]
        }
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: Space.section) {
                ScrollView(.horizontal) {
                    HStack(spacing: Space.close) {
                        ForEach(1...8, id: \.self) { number in
                            let reached = progress.completedCount >= number * 7
                            Button { camp = number } label: {
                                HStack(spacing: Space.tight) {
                                    if reached { Image(systemName: "checkmark").font(.caption2.weight(.black)) }
                                    Text("Camp \(number)")
                                }
                                .typography(.label)
                                .padding(.horizontal, Inset.chip).frame(minHeight: Metrics.minTapTarget)
                                .foregroundStyle(camp == number ? Palette.onAction : Palette.ink)
                                .background(camp == number ? Palette.action(for: path) : Palette.control, in: Capsule())
                            }
                            .buttonStyle(PressableButtonStyle())
                            .accessibilityAddTraits(camp == number ? .isSelected : [])
                        }
                    }
                }
                .scrollIndicators(.hidden)
                // Runs to the screen edge, so a cut-off chip reads as "scroll", not as a mistake.
                .contentMargins(.horizontal, Inset.page, for: .scrollContent)
                .padding(.horizontal, -Inset.page)
                VStack(alignment: .leading, spacing: Space.beside) {
                    HStack(spacing: Space.beside) {
                        IconTile(kind: .tent, path: path)
                        VStack(alignment: .leading, spacing: Space.tight) {
                            Text(status).typography(.caption).textCase(.uppercase).foregroundStyle(Palette.inkSecondary)
                            Text(names[safe: camp - 1] ?? "").typography(.title)
                        }
                    }
                    .accessibilityElement(children: .combine)
                    if progress.completedCount >= camp * 7 { flagRow }
                    VStack(spacing: 0) {
                        ForEach(camp * 7 - 6...camp * 7, id: \.self) { number in
                            stepRow(number)
                            if number < camp * 7 { Divider().padding(.leading, Metrics.stepMark + Space.beside) }
                        }
                    }
                    .padding(.horizontal, Inset.card)
                    .padding(.vertical, Space.tight)
                    .cardSurface()
                    .overlay(RoundedRectangle(cornerRadius: Metrics.cardRadius).strokeBorder(Palette.hairline, lineWidth: Stroke.hairline))
                    if let onPlans, camp >= 2, progress.completedCount < camp * 7 {
                        let layout = dynamicTypeSize.isAccessibilitySize
                            ? AnyLayout(VStackLayout(alignment: .leading, spacing: Space.close))
                            : AnyLayout(HStackLayout(spacing: Space.beside))
                        layout {
                            Text("This camp opens with BoldShift Pro.").typography(.caption).foregroundStyle(Palette.inkSecondary)
                                .fixedSize(horizontal: false, vertical: true)
                            Spacer(minLength: 0)
                            Button("See plans", action: onPlans)
                                .typography(.label).foregroundStyle(Palette.accent(for: path))
                                .frame(minHeight: Metrics.minTapTarget)
                                .accessibilityIdentifier("guide.plans")
                        }
                    }
                }
                VStack(alignment: .leading, spacing: Space.beside) {
                    Eyebrow("What helps")
                    VStack(alignment: .leading, spacing: Space.peer) {
                        ForEach(Array(tips.enumerated()), id: \.offset) { index, tip in
                            HStack(alignment: .top, spacing: Space.beside) {
                                Text("\(index + 1)").typography(.caption).foregroundStyle(Palette.accent(for: path))
                                    .frame(width: 26, height: 26).background(Palette.tint(for: path), in: Circle())
                                VStack(alignment: .leading, spacing: Space.tight) {
                                    Text(tip.0).typography(.label)
                                    Text(tip.1).typography(.caption).foregroundStyle(Palette.inkSecondary)
                                        .fixedSize(horizontal: false, vertical: true)
                                }
                            }
                        }
                    }
                }
                VStack(spacing: Space.beside) {
                    Button("Got it") { dismiss() }
                        .buttonStyle(PrimaryFillStyle(path: path))
                    Button(action: onAllSteps) {
                        Text("All 60 steps")
                            .typography(.button).foregroundStyle(Palette.inkSecondary)
                            .frame(maxWidth: .infinity, minHeight: Metrics.minTapTarget)
                            .contentShape(Rectangle())
                    }
                }
            }
            .padding(.horizontal, Inset.page)
            .padding(.top, Space.section)
        }
        .foregroundStyle(Palette.ink)
        .background(Palette.card.ignoresSafeArea())
        .presentationDetents([.large])
        .presentationDragIndicator(.visible)
        .onAppear { camp = initial }
    }

    /// The camp's flag, or a way to make one.
    private var flagRow: some View {
        let words = flags.first { $0.camp == camp }?.words
        return Button { onFlag(camp) } label: {
            HStack(spacing: Space.beside) {
                Image(systemName: "flag.fill").foregroundStyle(Palette.goldText).accessibilityHidden(true)
                Text(words.map { "\u{201C}\($0)\u{201D}" } ?? String(localized: "Make this camp's flag"))
                    .typography(.label).foregroundStyle(Palette.ink).multilineTextAlignment(.leading)
                Spacer(minLength: 0)
                Text(words == nil ? "Add" : "Change").typography(.caption).foregroundStyle(Palette.goldText)
            }
            .padding(Inset.button)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(Palette.goldTint, in: RoundedRectangle(cornerRadius: Metrics.chipCardRadius))
        }
        .buttonStyle(PressableButtonStyle())
        .accessibilityIdentifier("guide.flag")
    }

    private var status: String {
        let first = camp * 7 - 6, last = camp * 7
        if progress.completedCount >= last { return String(localized: "Camp \(camp) · Reached") }
        if progress.completedCount >= first - 1 { return String(localized: "Camp \(camp) · Steps \(first)–\(last) · Now") }
        return String(localized: "Camp \(camp) · Steps \(first)–\(last) · Preview")
    }

    private func stepRow(_ number: Int) -> some View {
        let done = number <= progress.completedCount
        let needsPlan = onPlans != nil && number > 7
        let current = number == progress.completedCount + 1
        return HStack(spacing: Space.beside) {
            ZStack {
                if done {
                    Circle().fill(Palette.fill(for: path))
                    Image(systemName: "checkmark").font(.caption2.weight(.black)).foregroundStyle(Palette.onAction)
                } else {
                    Circle().strokeBorder(current ? Palette.gold : Palette.hairline, lineWidth: current ? Stroke.selected : Stroke.outline)
                    Text("\(number)").typography(.caption).foregroundStyle(Palette.inkSecondary)
                }
            }
            .frame(width: Metrics.stepMark, height: Metrics.stepMark)
            Text(titles[safe: number - 1] ?? "").typography(.label)
                .foregroundStyle(done || current ? Palette.ink : Palette.inkSecondary)
            Spacer(minLength: 0)
            if current { Text(needsPlan ? "Next" : "Today").typography(.caption).foregroundStyle(Palette.goldText) }
        }
        .frame(minHeight: 52)
        .accessibilityElement(children: .combine)
        .accessibilityValue(done ? "Done" : current ? (needsPlan ? "Next, with Pro" : "Today") : "Coming up")
    }
}

/// Asked once, on opening the app after the widget was added (board 125).
private struct WidgetSparksOffer: View {
    let model: AppModel
    let path: Path
    let state: WidgetCard.State
    /// The content's height, so the sheet fits it.
    let onHeight: (CGFloat) -> Void
    @Environment(\.dismiss) private var dismiss
    @Environment(ToastCenter.self) private var toasts
    /// The medium widget's shape.
    private static let previewHeight: CGFloat = 150

    var body: some View {
        ScrollView {
            VStack(spacing: Space.section) {
                WidgetCard(state: state, wide: true)
                    .dynamicTypeSize(...DynamicTypeSize.xLarge)
                    .padding(Inset.button)
                    .frame(maxWidth: .infinity).frame(height: Self.previewHeight)
                    .background { WidgetCard.Backdrop(state: state).clipShape(RoundedRectangle(cornerRadius: Metrics.cardRadius)) }
                    .overlay(RoundedRectangle(cornerRadius: Metrics.cardRadius).strokeBorder(Palette.hairline, lineWidth: Stroke.hairline))
                VStack(spacing: Space.close) {
                    Text("Show your sparks on the widget?").typography(.display).accessibilityAddTraits(.isHeader)
                    Text("Only the number, and whether today's step is done.")
                        .typography(.body).foregroundStyle(Palette.inkSecondary)
                }
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
                VStack(spacing: Space.close) {
                    Button("Show my sparks") {
                        model.setWidgetProgress(true)
                        if model.widgetProgressEnabled { toasts.show(String(localized: "Your sparks are on the widget")) }
                        dismiss()
                    }
                    .buttonStyle(PrimaryFillStyle(path: path))
                    Button("Keep it private") { dismiss() }
                        .typography(.button).foregroundStyle(Palette.inkSecondary)
                        .frame(maxWidth: .infinity, minHeight: Metrics.minTapTarget)
                }
            }
            .padding(.horizontal, Inset.page)
            .padding(.top, Space.section)
            .padding(.bottom, Space.beside)
            .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { onHeight($0) }
        }
        .scrollBounceBehavior(.basedOnSize)
        .foregroundStyle(Palette.ink)
        .background(Palette.card.ignoresSafeArea())
        .floatingSheetStyle()
        .presentationDragIndicator(.visible)
    }
}

/// Mockup 36: the biggest celebration. Pip on the peak at sunrise, the climb in numbers,
/// then share it, start another path or keep practising.
private extension Profile {
    /// The climb to go to from the top of this one: open to them, and not finished.
    func nextPath(entitled: Bool) -> Path? {
        Path.allCases.first {
            $0 != selectedPath && progress(for: $0).completedCount < 60 && access(to: $0, entitled: entitled) != .locked
        }
    }
    func startTitle(_ path: Path) -> String {
        progress(for: path).completedCount == 0 ? String(localized: "Start \(path.title)") : String(localized: "Continue \(path.title)")
    }
}

private struct SummitView: View {
    let model: AppModel
    let profile: Profile
    let onPractice: () -> Void
    @Environment(\.dismiss) private var dismiss
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @State private var burst = 0
    @State private var sharing = false
    private var path: Path { profile.selectedPath }
    private var progress: PathProgress { profile.progress(for: path) }
    private var days: Int { Set(progress.completions.map(\.dayOrdinal)).count }
    private var nextPath: Path? { profile.nextPath(entitled: model.purchases.hasPro) }

    var body: some View {
        Group {
            if dynamicTypeSize.isAccessibilitySize {
                ScrollView { content }
            } else { content }
        }
        .foregroundStyle(Palette.ink)
        .background(LinearGradient(colors: [Palette.sunrise, Palette.goldTint, Palette.ground], startPoint: .top, endPoint: .bottom).ignoresSafeArea())
        .fullScreenCover(isPresented: $sharing) {
            ShareMomentView(moment: ShareMoment(count: 60, step: model.stepTitle(60, profile: profile)), path: path)
        }
        .signatureHaptic(.summit, trigger: burst) { _, new in new > 0 }
        .task {
            do { try await Task.sleep(for: .seconds(0.4)) } catch { return }
            guard !Task.isCancelled, burst == 0 else { return }
            burst += 1
        }
    }

    private var content: some View {
        VStack(spacing: Space.beside) {
            VStack(spacing: Space.tight) {
                Text("\(path.title) · Step 60").typography(.caption).textCase(.uppercase).tracking(0.5)
                    .foregroundStyle(Palette.goldText)
                Text("Summit reached.").typography(.display).accessibilityAddTraits(.isHeader)
            }
            .padding(.top, Space.peer)
            GeometryReader { geometry in
                let w = geometry.size.width, h = geometry.size.height
                let peak = CGPoint(x: w / 2, y: h * 0.42)
                let pip = min(PipSize.large, h * 0.42)
                ZStack {
                    Canvas { context, _ in
                        var far = SwiftUI.Path()
                        far.move(to: CGPoint(x: 0, y: h * 0.86)); far.addLine(to: CGPoint(x: w * 0.22, y: h * 0.7))
                        far.addLine(to: peak); far.addLine(to: CGPoint(x: w * 0.8, y: h * 0.68))
                        far.addLine(to: CGPoint(x: w, y: h * 0.78)); far.addLine(to: CGPoint(x: w, y: h)); far.addLine(to: CGPoint(x: 0, y: h))
                        context.fill(far, with: .color(Palette.snowMid))
                        var snow = SwiftUI.Path()
                        snow.move(to: peak); snow.addLine(to: CGPoint(x: peak.x - w * 0.12, y: peak.y + h * 0.13))
                        snow.addLine(to: CGPoint(x: peak.x - w * 0.04, y: peak.y + h * 0.09)); snow.addLine(to: CGPoint(x: peak.x + w * 0.02, y: peak.y + h * 0.13))
                        snow.addLine(to: CGPoint(x: peak.x + w * 0.1, y: peak.y + h * 0.1)); snow.closeSubpath()
                        context.fill(snow, with: .color(Palette.snow))
                        var near = SwiftUI.Path()
                        near.move(to: CGPoint(x: 0, y: h * 0.9)); near.addLine(to: CGPoint(x: w * 0.3, y: h * 0.8))
                        near.addLine(to: CGPoint(x: w * 0.65, y: h * 0.88)); near.addLine(to: CGPoint(x: w, y: h * 0.8))
                        near.addLine(to: CGPoint(x: w, y: h)); near.addLine(to: CGPoint(x: 0, y: h))
                        context.fill(near, with: .color(Palette.snowNear))
                    }
                    PipView(size: pip, mood: .celebrating)
                        .background { SparkBurst(trigger: burst, size: pip * 1.6, particles: Motion.summitSparkCount) }
                        .position(x: peak.x, y: peak.y - pip * 0.37)
                }
            }
            .mask(LinearGradient(stops: [.init(color: Palette.ink, location: 0.75), .init(color: Palette.ink.opacity(0), location: 1)],
                                 startPoint: .top, endPoint: .bottom))
            .padding(.horizontal, -Inset.page)
            .frame(height: dynamicTypeSize.isAccessibilitySize ? PipSize.hero : nil)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .accessibilityHidden(true)
            Text("Sixty steps of courage, one at a time. Look how far you've come.")
                .typography(.body).foregroundStyle(Palette.inkSecondary).multilineTextAlignment(.center)
            let statsLayout = dynamicTypeSize.isAccessibilitySize
                ? AnyLayout(VStackLayout(spacing: Space.close)) : AnyLayout(HStackLayout(spacing: Space.close))
            statsLayout {
                stat("\(profile.sparks(for: profile.selectedPath))", "sparks")
                stat("8", "camps")
                stat("\(days)", days == 1 ? "day" : "days")
            }
            Button("Keep practising this path") { dismiss(); onPractice() }
                .buttonStyle(PrimaryFillStyle(path: path))
                .disabled(model.busy)
            if let nextPath {
                Button(profile.startTitle(nextPath)) {
                    Task { if await model.select(nextPath) { dismiss() } }
                }
                .buttonStyle(SecondaryFillStyle())
                .disabled(model.busy)
            }
            QuietButton(title: "Show a friend") { sharing = true }
        }
        .padding(.horizontal, Inset.page)
        .padding(.bottom, Space.close)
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
}

/// The stretch of trail from today's platform to the next stop, in the scene's 390 × 844
/// coordinates, trimmed by `progress` so it can grow. It starts at the platform's rim and stops
/// short of the next stop, where Pip stands.
private struct WalkedSegment: Shape {
    var progress: Double
    let s: CGFloat
    let oy: CGFloat
    var animatableData: Double {
        get { progress }
        set { progress = newValue }
    }

    func path(in rect: CGRect) -> SwiftUI.Path {
        func pt(_ x: CGFloat, _ y: CGFloat) -> CGPoint { CGPoint(x: x * s, y: oy + y * s) }
        var curve = SwiftUI.Path()
        curve.move(to: pt(220, 600))
        curve.addCurve(to: pt(160, 500), control1: pt(210, 583.3), control2: pt(171.7, 528.3))
        let start = 0.14, end = 0.86
        guard progress > 0 else { return SwiftUI.Path() }
        return curve.trimmedPath(from: start, to: start + (end - start) * min(1, progress))
    }
}
