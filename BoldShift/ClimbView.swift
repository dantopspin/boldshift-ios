import StoreKit
import SwiftUI

struct ClimbView: View {
    let model: AppModel
    let profile: Profile
    /// Opens the Practice tab, from the "next step tomorrow" card.
    var onPractice: () -> Void = {}
    private var progress: PathProgress { profile.progress(for: profile.selectedPath) }
    /// Climb shows one sheet at a time, held as one value (several `.sheet`s on one view drop presentations).
    private enum ClimbSheet: Identifiable {
        case step, steps, pro, journal, note(ReflectionTarget), camp(Int)
        var id: String {
            switch self {
            case .camp(let number): "camp-\(number)"
            case .step: "step"
            case .steps: "steps"
            case .pro: "pro"
            case .journal: "journal"
            case .note(let target): "note-\(target.id)"
            }
        }
    }
    private enum ClimbCover: Identifiable {
        case flow(StepFlow), rehearsal, firstSpark, summit
        var id: String {
            switch self {
            case .flow(let flow): "flow-\(flow.id)"
            case .rehearsal: "rehearsal"
            case .firstSpark: "firstSpark"
            case .summit: "summit"
            }
        }
    }
    private enum Destination {
        case sheet(ClimbSheet), cover(ClimbCover)
    }
    private enum Presentation {
        case idle, showing(Destination), dismissing(Destination?)
    }
    @State private var presentation: Presentation = .idle
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    private var sheet: ClimbSheet? {
        guard case .showing(.sheet(let sheet)) = presentation else { return nil }
        return sheet
    }
    private var cover: ClimbCover? {
        guard case .showing(.cover(let cover)) = presentation else { return nil }
        return cover
    }
    private var sheetBinding: Binding<ClimbSheet?> {
        Binding(get: { sheet }, set: { value in
            if value == nil, sheet != nil { closePresentation() }
        })
    }
    private var coverBinding: Binding<ClimbCover?> {
        Binding(get: { cover }, set: { value in
            if value == nil, cover != nil { closePresentation() }
        })
    }
    private var presentationIdle: Bool {
        if case .idle = presentation { return true }
        return false
    }
    private func present(_ destination: Destination) {
        guard presentationIdle, scenePhase == .active else { return }
        presentation = .showing(destination)
        if case .cover(.firstSpark) = destination { firstSparkShown = true }
    }
    private func closePresentation(then next: Destination? = nil) {
        guard case .showing = presentation else { return }
        presentation = .dismissing(next)
    }
    private func didDismiss() {
        guard case .dismissing(let next) = presentation else { return }
        presentation = .idle
        if let next { present(next) }
    }
    private func openStep() {
        guard stepAvailable else { return }
        present(.sheet(.step))
    }
    private var stepAvailable: Bool {
        guard let today = model.day(for: profile) else { return false }
        return progress.availability(today: today, entitled: model.purchases.hasPro) == .ready
    }
    /// Top of the bottom card in window space; the trail keeps Pip above it.
    @State private var panelTop: CGFloat = .infinity
    /// "path-day" of the completion card the user closed with Done (mockup 17 replaces it).
    @AppStorage("climb.closedCompletion") private var closedCompletion = ""
    /// +1 each time a step is completed on this path; drives the one celebration (DESIGN.md 8.3).
    @State private var celebration = 0
    /// The opening line chosen in that rehearsal, shown on the step until it's done. Memory only.
    @State private var practisedLine: String?
    @ViewBuilder private func stepFlowView(_ flow: StepFlow) -> some View {
        switch flow {
        case .start(let challenge, let variant):
            StartStepFlow(model: model, challenge: challenge, variant: variant, path: path, practisedLine: practisedLine)
        case .finish(let challenge):
            FinishStepFlow(model: model, challenge: challenge, path: path, completedBefore: progress.completedCount,
                           variant: progress.attempt?.variant, earlierNote: earliestNote, campNames: campNames,
                           onFinished: {
                               guard let event = model.completionEvent, event.path == challenge.path,
                                     event.challengeID == challenge.id else {
                                   closePresentation()
                                   return
                               }
                               closedCompletion = "\(event.path.rawValue)-\(event.day)"
                               let total: Int
                               if case .ready(let latest) = model.launch {
                                   total = Path.allCases.reduce(0) { $0 + latest.progress(for: $1).completedCount }
                               } else { total = 0 }
                               if challenge.day == 60 {
                                   closePresentation(then: .cover(.summit))
                               } else if total == 1 && !firstSparkShown {
                                   closePresentation(then: .cover(.firstSpark))
                               } else { closePresentation() }
                           })
        }
    }

    private var rehearsalCover: some View {
        let next = stepAvailable ? model.next(for: profile) : nil
        let today: (number: Int, title: String)? = next.map { (number: $0.day, title: $0.title) }
        return NavigationStack {
            RehearsalView(situation: rehearsalSituation, path: path, today: today,
                          onGoToStep: { if stepAvailable { closePresentation(then: .sheet(.step)) } },
                          backTitle: "Back to Climb",
                          onPractisedLine: { practisedLine = $0 })
        }
    }
    private var rehearsalSituation: PracticeSituation {
        if let preferred = profile.preferredSituation { return preferred }
        switch path {
        case .social: return .conversation
        case .speaking: return .presentation
        case .assertiveness: return .boundary
        }
    }
    @AppStorage("climb.firstSparkShown") private var firstSparkShown = false
    /// +1 when a completed step reaches a camp (every 7th step): fireworks, once.
    @State private var campCelebration = 0
    /// Ids of the one-time Climb tips already seen (HView / ShowcaseView).
    @AppStorage("climb.seenTips") private var seenTips = ""
    /// Tips show only for the state Climb was opened in: an action here (start, finish,
    /// change version) holds them until the next visit, so they never cover what you just did.
    @State private var tipsAllowedFor: String?
    private var tipsKey: String {
        "\(path.rawValue)-\(progress.completedCount)-\(progress.attempt?.challengeID ?? 0)-\(progress.attempt?.variant.rawValue ?? "")"
    }
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private var path: Path { profile.selectedPath }
    private var campName: String? { model.curriculum?.campName(path: path, number: progress.currentCamp) }
    private var subtitle: String {
        if progress.reachedSummit { return String(localized: "Summit reached") }
        let step = String(localized: "Step \(progress.completedCount + 1) of 60")
        return campName.map { "\(step) · \($0)" } ?? step
    }

    var body: some View {
        TimelineView(.periodic(from: .now, by: 60)) { context in
            screen(today: model.day(for: profile, date: context.date))
        }
        .foregroundStyle(Palette.ink)
        .background(Palette.ground.ignoresSafeArea())
        .disabled(model.busy)
        .onChange(of: model.completionEvent) { _, event in
            guard let event, event.path == path else { return }
            practisedLine = nil
            // The finish flow owns its celebration. Never infer an event
            // from a restored count, and never queue a delayed presentation.
            if presentationIdle && scenePhase == .active {
                celebration += 1
                if progress.completedCount % 7 == 0 && progress.completedCount <= 56 { campCelebration += 1 }
            }
        }
        .onChange(of: path) { _, _ in
            practisedLine = nil
            if case .dismissing = presentation { presentation = .dismissing(nil) }
            else if !presentationIdle { closePresentation() }
        }
        .onChange(of: scenePhase) { _, phase in
            if phase == .background {
                practisedLine = nil
                if case .dismissing = presentation { presentation = .dismissing(nil) }
            }
        }
        .fullScreenCover(item: coverBinding, onDismiss: didDismiss) { current in
            switch current {
            case .flow(let flow): stepFlowView(flow)
            case .rehearsal: rehearsalCover
            case .firstSpark: FirstSparkView(path: path, completed: progress.completedCount)
            case .summit: SummitView(model: model, profile: profile, onPractice: onPractice)
            }
        }
        .sheet(item: sheetBinding, onDismiss: didDismiss) { current in
            switch current {
            case .pro: ProView(purchases: model.purchases, path: path, completed: progress.completedCount)
            case .camp(let number):
                CampGuide(progress: progress, path: path, initial: number, names: campNames, titles: stepTitles,
                          today: model.day(for: profile), entitled: model.purchases.hasPro) {
                    closePresentation(then: .sheet(.steps))
                }
            case .step: stepSheet
            case .note(let target): ReflectionEditor(model: model, target: target)
            case .journal:
                NavigationStack {
                    JournalView(model: model)
                        .toolbar { ToolbarItem(placement: .confirmationAction) { Button("Done") { closePresentation() } } }
                }
            case .steps:
                NavigationStack {
                    ScrollView { AllStepsList(model: model, profile: profile).padding(Metrics.pageInset) }
                        .brandPage()
                        .navigationTitle("All steps")
                        .navigationBarTitleDisplayMode(.inline)
                        .toolbar { ToolbarItem(placement: .confirmationAction) { Button("Done") { closePresentation() } } }
                }
            }
        }
    }

    @ViewBuilder private var stepSheet: some View {
        if stepAvailable, let today = model.day(for: profile), let challenge = model.next(for: profile) {
            // A stable large detent avoids measurement loops and clipped actions.
            ScrollView {
                ChallengeCard(model: model, challenge: challenge, progress: progress,
                              preference: profile.preference, today: today,
                              practisedLine: practisedLine,
                              onClose: { closePresentation() },
                              onStart: { variant in
                                  closePresentation(then: .cover(.flow(.start(challenge, variant))))
                              },
                              onFinish: {
                                  closePresentation(then: .cover(.flow(.finish(challenge))))
                              },
                              onRehearse: {
                                  closePresentation(then: .cover(.rehearsal))
                              })
                    .padding(.horizontal, Metrics.pageInset)
                    .padding(.top, Metrics.large)
                    .padding(.bottom, Metrics.small)
            }
            .scrollBounceBehavior(.basedOnSize)
            .background(Palette.card)
            .floatingSheetStyle()
            .presentationDetents([.large])
            .presentationDragIndicator(.visible)
        } else {
            VStack(spacing: Metrics.medium) {
                Text("This step is no longer available right now.").typography(.body)
                Button("Back to Climb") { closePresentation() }.buttonStyle(PrimaryFillStyle(path: path))
            }.padding(Metrics.pageInset)
        }
    }

    private var stepTitles: [String] { model.curriculum?.ordered(path).map(\.title) ?? [] }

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
        (1...9).map { model.curriculum?.campName(path: path, number: $0) ?? String(localized: "Final stretch") }
    }

    private func screen(today: Int?) -> some View {
        GeometryReader { geometry in
        if dynamicTypeSize.isAccessibilitySize || geometry.size.height < Metrics.compactJourneyHeight {
            // An accessible scrollable journey summary, rather than squeezing
            // an oversized bottom panel on top of the illustrated scene.
            ScrollView {
                VStack(alignment: .leading, spacing: Metrics.medium) {
                    ScreenTitle(LocalizedStringKey(path.title), subtitle: subtitle)
                    Button("Explore camps and steps") { present(.sheet(.camp(min(progress.currentCamp, 9)))) }
                        .buttonStyle(SecondaryFillStyle())
                    bottomPanel(today: today)
                }.padding(Metrics.pageInset)
            }
        } else {
            illustratedScreen(today: today)
        }
        }
    }

    private func illustratedScreen(today: Int?) -> some View {
        ZStack(alignment: .top) {
            Palette.skyTop.ignoresSafeArea()
            // Full-bleed trail behind the title and the bars, as in the mockup.
            JourneyCamera(progress: progress, path: path, today: today,
                          stepTitles: stepTitles, celebration: celebration,
                          pipResting: today.map { closedCompletion == "\(path.rawValue)-\($0)"
                              && progress.completions.last?.dayOrdinal == $0 } ?? false,
                          floor: panelTop,
                          campLimit: today.map { progress.availability(today: $0, entitled: model.purchases.hasPro) == .locked } ?? false)
            // The line under the title opens the current camp's guide (mockup 27).
            ScreenTitle(LocalizedStringKey(path.title), subtitle: subtitle,
                        subtitleAction: { present(.sheet(.camp(min(progress.completedCount / 7 + 1, 9)))) })
                .padding(.horizontal, Metrics.pageInset)
                .padding(.top, Metrics.small)
            if !reduceMotion {
                CampFireworks(path: path, trigger: campCelebration).ignoresSafeArea()
            }
        }
        .safeAreaInset(edge: .bottom, spacing: 0) {
            bottomPanel(today: today)
                .animation(reduceMotion ? Motion.crossFade : Motion.celebrate, value: celebration)
                .onGeometryChange(for: CGFloat.self) { $0.frame(in: .global).minY } action: { panelTop = $0 }
                .padding(.horizontal, Metrics.pageInset)
                .padding(.bottom, Metrics.medium)
        }
        // After the bottom card, so the dimming covers it and the Gentle link can be a target.
        // Tips wait until today's completion card is closed: they never interrupt a celebration.
        .coachMarks(active: progress.completedCount >= 1 && presentationIdle
                    && !celebrationShowing(today: today) && tipsKey == tipsAllowedFor, seen: $seenTips)
        .onAppear { tipsAllowedFor = tipsKey }
    }

    @ViewBuilder private func bottomPanel(today: Int?) -> some View {
        if let today {
            challengeSection(today: today)
        } else {
            BarCard { Text("Today's date couldn't be worked out. Your progress is safe.").typography(.body) }
        }
    }

    @ViewBuilder private func challengeSection(today: Int) -> some View {
        switch progress.availability(today: today, entitled: model.purchases.hasPro) {
        case .summit:
            if progress.completions.last?.dayOrdinal == today && closedCompletion != "\(path.rawValue)-\(today)" { completionCard } else {
                BarCard {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("All 8 camps · Step 60").typography(.caption).textCase(.uppercase).foregroundStyle(Palette.goldText)
                        Text("60 steps of courage").typography(.cardTitle).fixedSize(horizontal: false, vertical: true)
                    }
                    Spacer(minLength: 0)
                    BarButton(title: String(localized: "Celebrate"), path: path) { present(.cover(.summit)) }
                }
            }
        case .clockBehind:
            BarCard { Text("The date is earlier than your last saved step. Your progress is safe.").typography(.body) }
        case .completeToday:
            if closedCompletion == "\(path.rawValue)-\(today)" {
                tomorrowCard.transition(.opacity)
            } else {
                completionCard
                    .transition(reduceMotion ? .opacity : .move(edge: .bottom).combined(with: .opacity))
            }
        case .locked:
            // Mockup 34: the free limit as an arrival at Camp 1, not a wall.
            momentCard {
                Text("\(progress.completedCount) steps of courage")
                    .typography(.caption).textCase(.uppercase).tracking(0.5).foregroundStyle(Palette.goldText)
                    .fixedSize(horizontal: false, vertical: true)
                Text(progress.completedCount == 7 ? "You made it to Camp 1." : "Your progress is yours.").typography(.title).fixedSize(horizontal: false, vertical: true)
                Text("Continue with BoldShift Pro when you’re ready. Your completed steps, sparks and journal stay yours either way.")
                    .typography(.body).foregroundStyle(Palette.inkSecondary).fixedSize(horizontal: false, vertical: true)
                momentButtons {
                    Button("Practise for free", action: onPractice).buttonStyle(SecondaryFillStyle())
                } primary: {
                    Button("Keep climbing") { present(.sheet(.pro)) }.buttonStyle(PrimaryFillStyle(path: path))
                }
            }
        case .ready:
            if let challenge = model.next(for: profile),
               progress.pipState(today: today) == .returning, progress.attempt?.dayOrdinal != today {
                // Mockup 35: back after a break. No missed-days count; the gentle version first.
                let gentle = challenge.supports(.gentle)
                momentCard {
                    let eyebrow = Text("Step \(challenge.day) · Whenever you're ready").typography(.caption).textCase(.uppercase)
                        .foregroundStyle(Palette.inkSecondary)
                    let tag = Text("Gentle first").typography(.caption).foregroundStyle(Palette.goldText)
                        .padding(.horizontal, Metrics.small).padding(.vertical, 3)
                        .background(Palette.goldTint, in: RoundedRectangle(cornerRadius: Metrics.labelRadius))
                    ViewThatFits(in: .horizontal) {
                        HStack {
                            eyebrow.lineLimit(1)
                            Spacer(minLength: Metrics.small)
                            if gentle { tag }
                        }
                        VStack(alignment: .leading, spacing: Metrics.tight) {
                            eyebrow.fixedSize(horizontal: false, vertical: true)
                            if gentle { tag }
                        }
                    }
                    Text(challenge.title).typography(.cardTitle)
                    Text(gentle ? "After a break, Pip suggests the gentle version. Nothing was lost, and there's no catching up to do."
                                : "Nothing was lost, and there's no catching up to do. Pick it up whenever it suits you.")
                        .typography(.body).foregroundStyle(Palette.inkSecondary).fixedSize(horizontal: false, vertical: true)
                    momentButtons {
                        Button("See versions") { openStep() }.buttonStyle(SecondaryFillStyle())
                    } primary: {
                        Button(gentle ? "Start gently" : "Start") {
                            if gentle { present(.cover(.flow(.start(challenge, .gentle)))) } else { openStep() }
                        }
                        .buttonStyle(PrimaryFillStyle(path: path))
                    }
                }
            } else if let challenge = model.next(for: profile) {
                let active = progress.attempt.flatMap { $0.challengeID == challenge.id && $0.dayOrdinal == today ? $0 : nil }
                BarCard {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(active == nil ? stepEyebrow(challenge.day) : String(localized: "Step \(challenge.day) · \(active!.variant.title) version"))
                            .typography(.caption).textCase(.uppercase).foregroundStyle(Palette.inkSecondary)
                        Text(challenge.title).typography(.cardTitle).fixedSize(horizontal: false, vertical: true)
                        // Daily time 2 minutes (or a recent "too hard") makes gentle the suggestion.
                        let suggestsGentle = challenge.supports(.gentle)
                            && progress.recommendation(today: today, preference: profile.preference) == .gentle
                        Button(active != nil ? "Change or stop"
                               : suggestsGentle ? "Gentle version suggested"
                               : challenge.supports(.gentle) ? "Gentle version available" : "See details") {
                            openStep()
                        }
                        .typography(.caption)
                        .foregroundStyle(Palette.action(for: path))
                        .underline()
                        // A 44 pt tap area that takes only 30 pt of the card's height.
                        .frame(minHeight: Metrics.minTapTarget, alignment: .leading)
                        .contentShape(Rectangle())
                        .padding(.vertical, -7)
                        .coachMark(CoachMark(id: "gentle", order: 2, title: String(localized: "A gentler version, any day"),
                                             message: String(localized: "Every step has a smaller version. Pick it whenever today calls for it. It still counts.")))
                    }
                    Spacer(minLength: 0)
                    if active != nil {
                        BarButton(title: String(localized: "I did it"), path: path) { present(.cover(.flow(.finish(challenge)))) }
                    } else {
                        BarButton(title: String(localized: "Start"), path: path) { openStep() }
                    }
                }
            }
        }
    }

    /// Mockup 17: after Done, the next step waits for tomorrow; practise or open the journal meanwhile.
    private var tomorrowCard: some View {
        let next = progress.completedCount < 60 ? stepTitles[safe: progress.completedCount] : nil
        return VStack(alignment: .leading, spacing: Metrics.small) {
            HStack(spacing: Metrics.medium) {
                IconTile(kind: .clock, path: path)
                VStack(alignment: .leading, spacing: 0) {
                    Eyebrow("Next step opens tomorrow")
                    Text(next ?? String(localized: "Your next step")).typography(.cardTitle).fixedSize(horizontal: false, vertical: true)
                }
            }
            Text("One step a day keeps it light. Want to practise in the meantime?")
                .typography(.body).foregroundStyle(Palette.inkSecondary)
                .fixedSize(horizontal: false, vertical: true)
            momentButtons {
                Button("Open journal") { present(.sheet(.journal)) }.buttonStyle(SecondaryFillStyle())
            } primary: {
                Button("Practise now", action: onPractice).buttonStyle(PrimaryFillStyle(path: path))
            }
        }
        .padding(Metrics.cardPadding - 2)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Palette.card, in: RoundedRectangle(cornerRadius: Metrics.cardRadius))
        .shadow(color: Palette.ink.opacity(0.14), radius: 16, y: 6)
    }

    /// What the rating changes, in plain words. Mirrors `PathProgress.recommendation`.
    private func ratingReply(_ rating: DifficultyRating, after variant: Variant) -> LocalizedStringKey {
        switch rating {
        case .hard: "Thanks for telling us. Your next step will suggest the gentle version."
        case .right: "Good. Your next step stays at this pace."
        case .easy: variant == .gentle
            ? "Noted. If the next one feels easy too, we'll suggest the full version."
            : "Noted. You're ready for the full version."
        }
    }

    /// Two buttons side by side, stacked when large text needs the width.
    private func momentButtons<A: View, B: View>(@ViewBuilder _ secondary: () -> A, @ViewBuilder primary: () -> B) -> some View {
        let secondary = secondary(), primary = primary()
        return ViewThatFits(in: .horizontal) {
            HStack(spacing: Metrics.small) { secondary; primary }
            VStack(spacing: Metrics.small) { primary; secondary }
        }
        .padding(.top, Metrics.tight)
    }

    /// The taller bottom card used by moments (Camp 1 reached, welcome back).
    private func momentCard<Content: View>(@ViewBuilder _ content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: Metrics.small + 2) { content() }
            .lineLimit(nil)
            .padding(Metrics.cardPadding)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(Palette.card, in: RoundedRectangle(cornerRadius: Metrics.cardRadius))
            .shadow(color: Palette.ink.opacity(0.14), radius: 16, y: 6)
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
        VStack(alignment: .leading, spacing: Metrics.medium) {
            HStack(spacing: Metrics.small) {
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
                 : "That took courage. Pip is a little brighter, and your next step is ready tomorrow.")
                .typography(.body).foregroundStyle(Palette.inkSecondary)
            if let last = progress.completions.last {
                Eyebrow("How challenging was it? · Optional")
                let layout = dynamicTypeSize.isAccessibilitySize ? AnyLayout(VStackLayout(spacing: Metrics.small)) : AnyLayout(HStackLayout(spacing: Metrics.small))
                layout {
                    ForEach([DifficultyRating.easy, .right, .hard], id: \.self) { rating in
                        let on = last.rating == rating
                        Button {
                            Task { await model.rate(path: path, id: last.challengeID, rating: rating) }
                        } label: {
                            Text(rating == .easy ? "Too easy" : rating == .right ? "Just right" : "Too hard")
                                .typography(.caption)
                                .fixedSize(horizontal: false, vertical: true)
                                .foregroundStyle(on ? Palette.action(for: path) : Palette.ink)
                                .frame(maxWidth: .infinity, minHeight: 48)
                                .background(on ? Palette.tint(for: path) : Palette.card, in: RoundedRectangle(cornerRadius: Metrics.optionRadius))
                                .overlay(RoundedRectangle(cornerRadius: Metrics.optionRadius)
                                    .strokeBorder(on ? Palette.fill(for: path) : Palette.hairline, lineWidth: on ? 2.5 : 1.5))
                        }
                        .buttonStyle(PressableButtonStyle())
                        .accessibilityAddTraits(on ? .isSelected : [])
                    }
                }
                .haptic(.selection, trigger: last.rating)
                layout {
                    Button(last.reflection == nil ? "Add a note" : "Edit note") {
                        present(.sheet(.note(ReflectionTarget(path: path, completion: last))))
                    }
                    .buttonStyle(SecondaryFillStyle())
                    Button("Done") {
                        withAnimation(reduceMotion ? Motion.crossFade : Motion.smooth) {
                            closedCompletion = "\(path.rawValue)-\(last.dayOrdinal)"
                        }
                    }
                    .buttonStyle(PrimaryFillStyle(path: path))
                }
                .padding(.top, Metrics.tight)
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
        .padding(Metrics.cardPadding)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Palette.card, in: RoundedRectangle(cornerRadius: Metrics.cardRadius))
        .shadow(color: Palette.ink.opacity(0.14), radius: 16, y: 6)
        .animation(Motion.crossFade, value: progress.completions.last?.rating)
    }
}

/// The floating bar above the tab bar (DESIGN.md 9, Today bar).
private struct BarCard<Content: View>: View {
    @ViewBuilder var content: Content
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    var body: some View {
        let layout = dynamicTypeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: Metrics.medium))
            : AnyLayout(HStackLayout(spacing: Metrics.medium))
        layout { content }
            .padding(.vertical, 14).padding(.leading, 16).padding(.trailing, 12)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(Palette.card, in: RoundedRectangle(cornerRadius: Metrics.cardRadius))
            .shadow(color: Palette.ink.opacity(0.14), radius: 16, y: 6)
    }
}

private struct BarButton: View {
    let title: String
    let path: Path
    let action: () -> Void
    var body: some View {
        Button(action: action) {
            Text(title).typography(.button)
                .foregroundStyle(Palette.onAction)
                .padding(.horizontal, 20)
                .frame(minHeight: 48)
                .background(Palette.action(for: path), in: RoundedRectangle(cornerRadius: Metrics.buttonRadius))
                .background(alignment: .bottom) {
                    RoundedRectangle(cornerRadius: Metrics.buttonRadius)
                        .fill(Palette.actionDeep(for: path)).offset(y: Metrics.buttonLip)
                }
                .padding(.bottom, Metrics.buttonLip)
        }
        .buttonStyle(PressableButtonStyle())
    }
}

private struct ChallengeCard: View {
    let model: AppModel
    let challenge: Challenge
    let progress: PathProgress
    let preference: StartingPreference
    let today: Int
    var practisedLine: String?
    var onClose: () -> Void = {}
    /// Hands the chosen version to the start flow instead of starting at once.
    let onStart: (Variant) -> Void
    let onFinish: () -> Void
    /// Opens the matching rehearsal (Duolingo-style: practice sits on the path, not only in a tab).
    var onRehearse: (() -> Void)?
    @Environment(ToastCenter.self) private var toasts
    @State private var chosen: Variant?
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private var available: [Variant] {
        [Variant.gentle, .standard, .alternative].filter { challenge.supports($0) }
    }
    private var recommended: Variant {
        let value = progress.recommendation(today: today, preference: preference)
        return challenge.supports(value) ? value : .standard
    }
    private var selection: Variant { chosen.flatMap { available.contains($0) ? $0 : nil } ?? recommended }
    private var active: Attempt? {
        guard let attempt = progress.attempt, attempt.challengeID == challenge.id, attempt.dayOrdinal == today else { return nil }
        return attempt
    }

    var body: some View {
        VStack(alignment: .leading, spacing: Metrics.medium) {
            Text(active.map { "Step \(challenge.day) of 60 · \($0.variant.title) version" } ?? "Step \(challenge.day) of 60")
                .typography(.caption)
                .textCase(.uppercase)
                .foregroundStyle(Palette.inkSecondary)
            Text(challenge.title).typography(.display).accessibilityAddTraits(.isHeader)
            if let active {
                Text(challenge.text(for: active.variant) ?? challenge.description).typography(.body)
                Text("Only practise in a safe, appropriate setting. Stop whenever you need to.")
                    .typography(.caption).foregroundStyle(Palette.inkSecondary)
                PrimaryButton(title: String(localized: "I did it"), path: challenge.path) {
                    onFinish()
                }
                Button("Stop and choose again") {
                    Task { await model.deferAttempt(path: challenge.path) }
                }
                .typography(.button)
                .foregroundStyle(Palette.inkSecondary)
                .frame(maxWidth: .infinity, minHeight: Metrics.minTapTarget)
            } else {
                Text(challenge.description).typography(.body).foregroundStyle(Palette.inkSecondary)
                    .fixedSize(horizontal: false, vertical: true)
                if !challenge.proTip.isEmpty {
                    // Mockup 2: Pip's tip in a gold card.
                    HStack(alignment: .top, spacing: 10) {
                        PipView(size: 34, glow: false, idle: false)
                        (Text("Pip's tip: ").foregroundStyle(Palette.goldText) + Text(challenge.proTip))
                            .typography(.caption)
                            .foregroundStyle(Palette.onGold)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    .padding(.horizontal, Metrics.medium).padding(.vertical, 10)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(Palette.goldTint, in: RoundedRectangle(cornerRadius: Metrics.chipCardRadius))
                }
                if let practisedLine {
                    // Pocket-ready: the line you rehearsed, right where you'll need it.
                    VStack(alignment: .leading, spacing: 2) {
                        Text("The line you practised").typography(.caption).textCase(.uppercase).tracking(0.5)
                            .foregroundStyle(Palette.goldText)
                        Text("\u{201C}\(practisedLine)\u{201D}").typography(.cardTitle).foregroundStyle(Palette.ink)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    .padding(Metrics.medium)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(Palette.goldTint, in: RoundedRectangle(cornerRadius: Metrics.chipCardRadius))
                    .accessibilityElement(children: .combine)
                }
                if available.count > 1 {
                    Eyebrow("Choose your version")
                    VStack(spacing: Metrics.small) {
                        ForEach(available, id: \.self) { variant in
                            VersionOption(variant: variant, path: challenge.path,
                                          detail: variant == .standard ? nil : challenge.text(for: variant),
                                          selected: variant == selection,
                                          suggested: variant == recommended) {
                                withAnimation(reduceMotion ? nil : Motion.snappy) { chosen = variant }
                            }
                        }
                    }
                }
                if let onRehearse, active == nil {
                    Button(action: onRehearse) {
                        HStack(spacing: Metrics.medium) {
                            IconTile(kind: .practice, path: challenge.path)
                            VStack(alignment: .leading, spacing: 1) {
                                Text("Rehearse it with Pip first").typography(.label).foregroundStyle(Palette.ink)
                                Text("3 short parts. Nothing is recorded.").typography(.caption).foregroundStyle(Palette.inkSecondary)
                            }
                            Spacer(minLength: 0)
                            Image(systemName: "chevron.right").font(.footnote.weight(.bold)).foregroundStyle(Palette.disabledMark)
                                .accessibilityHidden(true)
                        }
                        .padding(Metrics.medium)
                        .background(Palette.ground, in: RoundedRectangle(cornerRadius: Metrics.chipCardRadius))
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(PressableButtonStyle())
                }
                Text("Only practise in a safe, appropriate setting. You can stop at any time.")
                    .typography(.caption).foregroundStyle(Palette.inkSecondary)
                PrimaryButton(title: String(localized: "Start step"), path: challenge.path) {
                    onStart(selection)
                }
                Button("Not today") {
                    onClose()
                    // End on a kind word, not a closed door.
                    toasts.show(String(localized: "That's okay. Pip will be here when you're ready."))
                }
                    .typography(.button)
                    .foregroundStyle(Palette.inkSecondary)
                    .frame(maxWidth: .infinity, minHeight: Metrics.minTapTarget)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

/// One selectable version: ring + tint + filled check when selected (DESIGN.md 9).
private struct VersionOption: View {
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
            HStack(spacing: Metrics.medium) {
                ZStack {
                    Circle().strokeBorder(selected ? .clear : Palette.disabledMark, lineWidth: 2)
                    if selected {
                        Circle().fill(Palette.fill(for: path))
                        Image(systemName: "checkmark").font(.caption.weight(.black)).foregroundStyle(Palette.onAction)
                    }
                }
                .frame(width: 22, height: 22)
                VStack(alignment: .leading, spacing: 1) {
                    HStack(spacing: 6) {
                        Text(variant.title).typography(.button)
                        if suggested {
                            Text("Suggested").typography(.caption)
                                .foregroundStyle(Palette.goldText)
                                .padding(.horizontal, 7).padding(.vertical, 2)
                                .background(Palette.goldTint, in: Capsule())
                        }
                    }
                    Text(summary).typography(.caption).foregroundStyle(Palette.inkSecondary)
                        .lineLimit(3).fixedSize(horizontal: false, vertical: true)
                }
                Spacer(minLength: 0)
            }
            .padding(.horizontal, 14).padding(.vertical, 10)
            .foregroundStyle(Palette.ink)
            .background(selected ? Palette.tint(for: path) : Palette.card, in: RoundedRectangle(cornerRadius: Metrics.chipCardRadius))
            .overlay(RoundedRectangle(cornerRadius: Metrics.chipCardRadius).strokeBorder(selected ? Palette.fill(for: path) : Palette.hairline,
                                                                    lineWidth: selected ? 2.5 : 1.5))
        }
        .buttonStyle(PressableButtonStyle())
        .accessibilityAddTraits(selected ? .isSelected : [])
    }
}

/// Stable-size camera surface: only the artwork transitions. The challenge
/// controls do not move when the user switches between Trail and Map.
private struct JourneyCamera: View {
    let progress: PathProgress
    let path: Path
    let today: Int?
    var stepTitles: [String] = []
    var celebration = 0
    var pipResting = false
    var floor: CGFloat = .infinity
    /// The free steps are done: the front platform is Camp 1 (mockup 34).
    var campLimit = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private var pipMood: PipView.Mood {
        if campLimit || progress.reachedSummit { return .celebrating }
        guard let today else { return .happy }
        return progress.pipState(today: today) == .returning && !startedToday ? .welcoming : .happy
    }

    var body: some View {
        ZStack {
            TrailScene(progress: progress, path: path, celebration: celebration, pipResting: pipResting, floor: floor,
                       doneToday: today != nil && progress.completions.last?.dayOrdinal == today,
                       stepTitles: stepTitles, pipLine: pipMessage, pipMood: pipMood, campLimit: campLimit)
                .ignoresSafeArea()
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Trail")
        .accessibilityIdentifier("trailScene")
        .accessibilityValue(progress.reachedSummit ? "Summit reached"
            : "Step \(progress.completedCount + 1) of 60. \(progress.camps.filter { $0.reached && !$0.isSummit }.count) of 8 camps reached. \(pipMessage)")
    }

    /// A step begun today: the welcome is over once you've started.
    private var startedToday: Bool { today != nil && progress.attempt?.dayOrdinal == today }

    private var pipMessage: String {
        guard let today else { return "One step at a time." }
        switch progress.pipState(today: today) {
        case .firstStep: return "Every climb starts somewhere."
        case .ready: return "Ready when you are."
        case .returning where startedToday: return "Ready when you are."
        case .returning:
            let sparks = progress.completedCount
            return sparks == 1 ? String(localized: "Welcome back! Your spark is right where you left it.")
                : String(localized: "Welcome back! Your \(sparks) sparks are right where you left them.")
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
    var celebration = 0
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
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    /// At accessibility sizes the header and card take the room the trail's chips and bubble
    /// sit in, so they'd collide. Pip's line is still read by VoiceOver from the trail.
    private var largeText: Bool { dynamicTypeSize.isAccessibilitySize }
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private var frontDone: Bool { doneToday || progress.reachedSummit || campLimit }

    /// Path idea 3 (mockups 30–32): the land changes as you climb. Welcome keeps the classic sky.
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

    var body: some View {
        GeometryReader { geometry in
            let s = geometry.size.width / 390
            let oy = geometry.size.height - 844 * s
            let ahead = showsPip && frontDone && front < 60 && !campLimit
            let feet = geometry.frame(in: .global).minY + oy + (ahead ? (pipResting ? 504 : 472) : 612) * s
            let lift = floor.isFinite ? max(0, feet + Metrics.medium - floor) : 0
            ZStack(alignment: .topLeading) {
                // Drawn taller than the screen so a lifted scene never shows an edge.
                Canvas { context, size in draw(context, size: size, s: s, oy: oy) }
                    .frame(width: geometry.size.width, height: geometry.size.height + 400 * s)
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
                    case .near: (196, 488)
                    case .middle: (176, 418)
                    case .far: (198, 356)
                    }
                    Text("Camp \(camp) · Step \(camp * 7)")
                        .typography(.caption)
                        .foregroundStyle(Palette.goldText)
                        .padding(.horizontal, Metrics.small).padding(.vertical, Metrics.tight)
                        .background(Palette.card.opacity(0.94), in: RoundedRectangle(cornerRadius: Metrics.labelRadius))
                        .dynamicTypeSize(.large)
                        .offset(x: anchor.0 * s, y: oy + anchor.1 * s)
                }
                if showsPip, progress.completedCount > 0 {
                    HStack(spacing: 6) {
                        SparkleShape().fill(Palette.gold).frame(width: 13, height: 13)
                        // The count ticks over when a step is finished (native numeric text, no library).
                        Text(progress.completedCount == 1 ? "1 spark" : "\(progress.completedCount) sparks")
                            .typography(.caption).foregroundStyle(Palette.goldText)
                            .contentTransition(reduceMotion ? .opacity : .numericText(value: Double(progress.completedCount)))
                            .animation(reduceMotion ? Motion.crossFade : Motion.smooth, value: progress.completedCount)
                    }
                    .padding(.horizontal, 10).padding(.vertical, 6)
                    .background(Palette.card.opacity(0.94), in: RoundedRectangle(cornerRadius: Metrics.iconTileRadius))
                    .shadow(color: Palette.ink.opacity(0.08), radius: 6, y: 4)
                    .dynamicTypeSize(.large)
                    // Just above whichever bottom card is showing, never under it.
                    .offset(x: 18 * s, y: min(oy + 600 * s, (floor.isFinite ? floor - geometry.frame(in: .global).minY + lift : .infinity) - 44))
                    .accessibilityLabel("\(progress.completedCount) steps behind you")
                }
                if !frontDone, !largeText, front < 60, stepTitles.indices.contains(front), !(showsPip && campSlot == .near) {
                    let nextTitle = stepTitles[front]
                    VStack(alignment: .leading, spacing: 0) {
                        Text(frontDone ? "Tomorrow · Step \(front + 1)" : "Next · Step \(front + 1)")
                            .typography(.caption).textCase(.uppercase)
                            .foregroundStyle(Palette.inkSecondary)
                        // Two lines, so a title never stops mid-word ("Ask a Simple Que…").
                        Text(nextTitle).typography(.caption).foregroundStyle(Palette.ink).lineLimit(2)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    .padding(.horizontal, 10).padding(.vertical, 6)
                    .frame(maxWidth: 134 * s, alignment: .leading)
                    .background(Palette.card, in: RoundedRectangle(cornerRadius: Metrics.iconTileRadius))
                    .shadow(color: Palette.ink.opacity(0.08), radius: 6, y: 4)
                    .dynamicTypeSize(.large)
                    .offset(x: 18 * s, y: oy + 474 * s)
                }
                if showsPip {
                    // Once today's step is done, Pip hops forward to the next stop, above the
                    // completion card (mockup 3), and stays a little smaller with the distance.
                    // Leaping toward the next stop after Done's card (mockup 3), resting on it after (mockup 17).
                    let k = (ahead ? (pipResting ? 1.0 : 1.25) : campLimit ? 1.35 : 1.5) * CGFloat(progress.pipScale)
                    let stand: (CGFloat, CGFloat) = ahead ? (pipResting ? (160, 498) : (176, 470)) : campLimit ? (196, 598) : (220, 598)
                    PipView(size: 68 * k * s, mood: pipResting ? .resting : pipMood, idle: false)
                        .keyframeAnimator(initialValue: Hop(), trigger: reduceMotion ? 0 : celebration) { pip, hop in
                            pip.scaleEffect(x: hop.stretch, y: 2 - hop.stretch, anchor: .bottom)
                                .offset(y: hop.lift * 40 * k * s)
                        } keyframes: { _ in
                            KeyframeTrack(\.lift) {
                                SpringKeyframe(0, duration: 0.12)
                                SpringKeyframe(-0.55, duration: 0.28)
                                SpringKeyframe(0, duration: 0.26)
                            }
                            KeyframeTrack(\.stretch) {
                                SpringKeyframe(1.12, duration: 0.12)
                                SpringKeyframe(0.94, duration: 0.28)
                                SpringKeyframe(1.08, duration: 0.10)
                                SpringKeyframe(1, duration: 0.20)
                            }
                        }
                        .background { SparkBurst(trigger: reduceMotion ? 0 : celebration, size: 120 * s) }
                        .position(x: stand.0 * s, y: oy + (stand.1 - 24 * k) * s)
                        .animation(reduceMotion ? nil : Motion.celebrate, value: ahead)
                        .allowsHitTesting(false)
                    if let pipLine, !frontDone, !largeText {
                        TypewriterText(text: pipLine)
                            .typography(.caption)
                            .foregroundStyle(Palette.ink)
                            .fixedSize(horizontal: false, vertical: true)
                            .padding(.horizontal, 11).padding(.vertical, 9)
                            .frame(width: 100 * s, alignment: .leading)
                            .background(Palette.card, in: RoundedRectangle(cornerRadius: Metrics.chipCardRadius))
                            .overlay(alignment: .topLeading) {
                                Rectangle().fill(Palette.card).frame(width: 12, height: 12)
                                    .rotationEffect(.degrees(45)).offset(x: -5, y: 22)
                            }
                            .shadow(color: Palette.ink.opacity(0.10), radius: 9, y: 6)
                            .dynamicTypeSize(.large)
                            .offset(x: 280 * s, y: oy + 486 * s)
                            .accessibilityHidden(true)
                    }
                }
            }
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
                withAnimation(Motion.walk) { walk = 1 }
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
        guard !reduceMotion, !firstVisit else { return }
        glide = -110
        withAnimation(Motion.glide) { glide = 0 }
    }

    /// Path idea 3: what grows beside the trail at each altitude.
    private func drawBiome(_ context: GraphicsContext, ellipse: (CGFloat, CGFloat, CGFloat, CGFloat) -> SwiftUI.Path,
                           pt: (CGFloat, CGFloat) -> CGPoint, s: CGFloat) {
        switch biome {
        case .classic: break
        case .foothills:
            for (x, y, r) in [(40, 560, 18), (62, 548, 12), (350, 575, 20), (330, 590, 12), (30, 700, 24), (365, 690, 22)] as [(CGFloat, CGFloat, CGFloat)] {
                context.fill(ellipse(x, y, r, r * 0.55), with: .color(Palette.hillBush.opacity(0.75)))
            }
            for (x, y, warm) in [(52, 640, true), (70, 660, false), (338, 650, true), (352, 630, false), (40, 760, true), (360, 770, false)] as [(CGFloat, CGFloat, Bool)] {
                context.fill(ellipse(x, y, 2.2, 2.2), with: .color(warm ? Palette.pipGlow : Palette.card))
            }
        case .forest:
            context.fill(ellipse(310, 420, 56, 9), with: .color(Palette.lake))
            context.fill(ellipse(300, 418, 26, 3), with: .color(Palette.card.opacity(0.7)))
            for (x, y, h) in [(28, 560, 46), (58, 580, 38), (40, 620, 52), (350, 560, 44), (372, 600, 50), (330, 610, 36),
                              (20, 720, 64), (370, 720, 60), (300, 470, 22), (90, 470, 20)] as [(CGFloat, CGFloat, CGFloat)] {
                let w = h * 0.55
                context.fill(SwiftUI.Path { shape in
                    shape.move(to: pt(x, y - h))
                    shape.addLine(to: pt(x + w / 2, y - h * 0.35))
                    shape.addLine(to: pt(x + w * 0.3, y - h * 0.35))
                    shape.addLine(to: pt(x + w * 0.6, y))
                    shape.addLine(to: pt(x - w * 0.6, y))
                    shape.addLine(to: pt(x - w * 0.3, y - h * 0.35))
                    shape.addLine(to: pt(x - w / 2, y - h * 0.35))
                    shape.closeSubpath()
                },
                             with: .color(Palette.pine))
                context.fill(SwiftUI.Path { shape in
                    shape.move(to: pt(x, y - h))
                    shape.addLine(to: pt(x - w / 2, y - h * 0.35))
                    shape.addLine(to: pt(x - w * 0.3, y - h * 0.35))
                    shape.addLine(to: pt(x - w * 0.6, y))
                    shape.addLine(to: pt(x, y))
                    shape.closeSubpath()
                },
                             with: .color(Palette.pineLight.opacity(0.55)))
            }
        case .alpine:
            for (x, y, rx, ry) in [(40, 560, 30, 7), (350, 580, 34, 8), (60, 700, 40, 9), (345, 720, 44, 10), (110, 420, 22, 4), (280, 430, 26, 5)] as [(CGFloat, CGFloat, CGFloat, CGFloat)] {
                context.fill(ellipse(x, y, rx, ry), with: .color(Palette.card.opacity(0.9)))
            }
            context.fill(SwiftUI.Path { shape in
            shape.move(to: pt(150, 245))
            shape.addLine(to: pt(120, 300))
            shape.addLine(to: pt(180, 300))
            shape.closeSubpath()
            shape.move(to: pt(262, 250))
            shape.addLine(to: pt(240, 290))
            shape.addLine(to: pt(290, 290))
            shape.closeSubpath()
        }, with: .color(Palette.card.opacity(0.85)))
        }
    }

    // MARK: Drawing

    private func draw(_ context: GraphicsContext, size: CGSize, s: CGFloat, oy: CGFloat) {
        func pt(_ x: CGFloat, _ y: CGFloat) -> CGPoint { CGPoint(x: x * s, y: oy + y * s) }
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
        let white = Palette.card

        // Sky, sun and three ridges with haze between them.
        context.fill(full, with: .linearGradient(Gradient(colors: [Palette.skyTop, Palette.skyBottom]),
                                                 startPoint: .zero, endPoint: pt(0, 844)))
        context.fill(ellipse(292, 200, 90, 90), with: .radialGradient(
            Gradient(stops: [.init(color: Palette.sun, location: 0), .init(color: Palette.sun.opacity(0.7), location: 0.45),
                             .init(color: Palette.sun.opacity(0), location: 1)]),
            center: pt(292, 200), startRadius: 0, endRadius: 90 * s))
        context.fill(SwiftUI.Path { shape in
            shape.move(to: pt(-20, 300))
            shape.addLine(to: pt(40, 262))
            shape.addLine(to: pt(80, 278))
            shape.addLine(to: pt(130, 240))
            shape.addLine(to: pt(170, 256))
            shape.addLine(to: pt(210, 226))
            shape.addLine(to: pt(262, 250))
            shape.addLine(to: pt(320, 220))
            shape.addLine(to: pt(410, 262))
            shape.addLine(to: pt(410, 380))
            shape.addLine(to: pt(-20, 380))
            shape.closeSubpath()
        },
                     with: .color(ridges[0]))
        context.fill(SwiftUI.Path { shape in
            shape.move(to: pt(-20, 340))
            shape.addLine(to: pt(40, 290))
            shape.addLine(to: pt(95, 312))
            shape.addLine(to: pt(150, 245))
            shape.addLine(to: pt(200, 168))
            shape.addLine(to: pt(252, 236))
            shape.addLine(to: pt(300, 262))
            shape.addLine(to: pt(352, 232))
            shape.addLine(to: pt(410, 286))
            shape.addLine(to: pt(410, 400))
            shape.addLine(to: pt(-20, 400))
            shape.closeSubpath()
        },
                     with: .color(ridges[1]))
        context.fill(SwiftUI.Path { shape in
            shape.move(to: pt(200, 168))
            shape.addLine(to: pt(184, 196))
            shape.addLine(to: pt(193, 191))
            shape.addLine(to: pt(200, 202))
            shape.addLine(to: pt(208, 190))
            shape.addLine(to: pt(217, 196))
            shape.closeSubpath()
            shape.move(to: pt(150, 245))
            shape.addLine(to: pt(141, 260))
            shape.addLine(to: pt(147, 257))
            shape.addLine(to: pt(152, 263))
            shape.addLine(to: pt(157, 256))
            shape.closeSubpath()
        },
                     with: .color(white))
        let haze = [Gradient.Stop(color: white.opacity(0), location: 0), .init(color: white.opacity(0.75), location: 1)]
        context.fill(rect(0, 230, 390, 170), with: vertical(230, 400, haze))
        context.fill(SwiftUI.Path { shape in
            shape.move(to: pt(-20, 392))
            shape.addLine(to: pt(60, 338))
            shape.addLine(to: pt(140, 366))
            shape.addLine(to: pt(200, 330))
            shape.addLine(to: pt(262, 356))
            shape.addLine(to: pt(332, 326))
            shape.addLine(to: pt(410, 366))
            shape.addLine(to: pt(410, 1300))
            shape.addLine(to: pt(-20, 1300))
            shape.closeSubpath()
        },
                     with: .color(ridges[2]))
        var hazy = context
        hazy.opacity = 0.6
        hazy.fill(rect(0, 330, 390, 120), with: vertical(330, 450, haze))
        context.fill(SwiftUI.Path { shape in
            shape.move(to: pt(-20, 1300))
            shape.addLine(to: pt(-20, 438))
            shape.addCurve(to: pt(140, 488), control1: pt(40, 428), control2: pt(100, 452))
            shape.addCurve(to: pt(50, 900), control1: pt(118, 600), control2: pt(92, 720))
            shape.addLine(to: pt(40, 1300))
            shape.closeSubpath()
        }, with: .color(ridges[3]))
        context.fill(SwiftUI.Path { shape in
            shape.move(to: pt(410, 1300))
            shape.addLine(to: pt(410, 446))
            shape.addCurve(to: pt(252, 490), control1: pt(350, 436), control2: pt(290, 462))
            shape.addCurve(to: pt(370, 900), control1: pt(300, 590), control2: pt(340, 720))
            shape.addLine(to: pt(380, 1300))
            shape.closeSubpath()
        }, with: .color(ridges[3]))
        drawBiome(context, ellipse: ellipse, pt: pt, s: s)
        for (x, y, rx, ry) in [(70, 300, 38, 8), (90, 292, 18, 8), (338, 320, 30, 7), (352, 314, 14, 6)] as [(CGFloat, CGFloat, CGFloat, CGFloat)] {
            context.fill(ellipse(x, y, rx, ry), with: .color(white.opacity(0.85)))
        }

        // The summit flag, always there.
        context.fill(ellipse(200, 156, 18, 18), with: .color(Palette.pipGlow.opacity(0.5)))
        var pole = SwiftUI.Path(); pole.move(to: pt(200, 168)); pole.addLine(to: pt(200, 144))
        context.stroke(pole, with: .color(Palette.goldText), style: StrokeStyle(lineWidth: 2 * s, lineCap: .round))
        context.fill(SwiftUI.Path { shape in
            shape.move(to: pt(200, 144))
            shape.addLine(to: pt(212, 148.5))
            shape.addLine(to: pt(200, 153))
            shape.closeSubpath()
        }, with: .color(Palette.gold))

        // The road: curb, surface, the walked part and today's warm light.
        func roadShape(offset: CGFloat) -> SwiftUI.Path {
            SwiftUI.Path { shape in
            shape.move(to: pt(80, 1300 + offset))
            shape.addLine(to: pt(80, 900 + offset))
            shape.addCurve(to: pt(155, 700 + offset), control1: pt(92.5, 825.0 + offset), control2: pt(142.0, 741.7 + offset))
            shape.addCurve(to: pt(158, 600 + offset), control1: pt(168.0, 658.3 + offset), control2: pt(163.8, 633.3 + offset))
            shape.addCurve(to: pt(120, 500 + offset), control1: pt(152.2, 566.7 + offset), control2: pt(125.7, 528.3 + offset))
            shape.addCurve(to: pt(124, 430 + offset), control1: pt(114.3, 471.7 + offset), control2: pt(117.5, 451.7 + offset))
            shape.addCurve(to: pt(159, 370 + offset), control1: pt(130.5, 408.3 + offset), control2: pt(148.7, 388.3 + offset))
            shape.addCurve(to: pt(186, 320 + offset), control1: pt(169.3, 351.7 + offset), control2: pt(180.0, 334.2 + offset))
            shape.addCurve(to: pt(195, 285 + offset), control1: pt(192.0, 305.8 + offset), control2: pt(193.0, 298.3 + offset))
            shape.addCurve(to: pt(198, 240 + offset), control1: pt(197.0, 271.7 + offset), control2: pt(197.5, 247.5 + offset))
            shape.addLine(to: pt(202, 240 + offset))
            shape.addCurve(to: pt(205, 285 + offset), control1: pt(202.5, 247.5 + offset), control2: pt(204.7, 271.7 + offset))
            shape.addCurve(to: pt(204, 320 + offset), control1: pt(205.3, 298.3 + offset), control2: pt(206.3, 305.8 + offset))
            shape.addCurve(to: pt(191, 370 + offset), control1: pt(201.7, 334.2 + offset), control2: pt(195.7, 351.7 + offset))
            shape.addCurve(to: pt(176, 430 + offset), control1: pt(186.3, 388.3 + offset), control2: pt(174.5, 408.3 + offset))
            shape.addCurve(to: pt(200, 500 + offset), control1: pt(177.5, 451.7 + offset), control2: pt(182.3, 471.7 + offset))
            shape.addCurve(to: pt(282, 600 + offset), control1: pt(217.7, 528.3 + offset), control2: pt(261.2, 566.7 + offset))
            shape.addCurve(to: pt(325, 700 + offset), control1: pt(302.8, 633.3 + offset), control2: pt(318.7, 658.3 + offset))
            shape.addCurve(to: pt(330, 900 + offset), control1: pt(331.3, 741.7 + offset), control2: pt(320.8, 825.0 + offset))
            shape.addLine(to: pt(330, 1300 + offset))
            shape.closeSubpath()
        }
        }
        context.fill(roadShape(offset: 7), with: .color(Palette.roadCurb))
        let surface = roadShape(offset: 0)
        context.fill(surface, with: vertical(900, 240, [.init(color: white, location: 0), .init(color: Palette.roadMid, location: 0.6),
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
            context.stroke(SwiftUI.Path { shape in
            shape.move(to: pt(200, 1300))
            shape.addLine(to: pt(200, 900))
            shape.addCurve(to: pt(240, 700), control1: pt(206.7, 825.0), control2: pt(236.7, 741.7))
            shape.addCurve(to: pt(220, 600), control1: pt(243.3, 658.3), control2: pt(223.3, 616.7))
        },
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
            context.stroke(SwiftUI.Path { shape in
            shape.move(to: pt(220, 600))
            shape.addCurve(to: pt(160, 500), control1: pt(210.0, 583.3), control2: pt(171.7, 528.3))
            shape.addCurve(to: pt(150, 430), control1: pt(148.3, 471.7), control2: pt(147.5, 451.7))
            shape.addCurve(to: pt(175, 370), control1: pt(152.5, 408.3), control2: pt(167.5, 388.3))
            shape.addCurve(to: pt(195, 320), control1: pt(182.5, 351.7), control2: pt(190.8, 334.2))
            shape.addCurve(to: pt(200, 285), control1: pt(199.2, 305.8), control2: pt(199.2, 298.3))
        },
                           with: .color(Palette.disabledMark), style: StrokeStyle(lineWidth: 2.5 * s, lineCap: .round, dash: [1 * s, 8 * s]))
            context.fill(SwiftUI.Path { shape in
            shape.move(to: pt(196, 285))
            shape.addLine(to: pt(200, 277))
            shape.addLine(to: pt(204, 285))
            shape.closeSubpath()
        }, with: .color(Palette.gold))
            context.fill(ellipse(195, 320, 6, 2), with: .color(Palette.stopSide))
        }

        // Stops ahead, far to near: the next camp's tent, then two numbered stops.
        func stop(_ x: CGFloat, _ y: CGFloat, rx: CGFloat, ry: CGFloat, side: CGFloat, number: Int, font: CGFloat) {
            guard number <= 60 else { return }
            let camp = number % 7 == 0 && number <= 56
            context.fill(rect(x - rx, y, rx * 2, side), with: .color(camp ? Palette.tentSide : Palette.stopSide))
            context.fill(ellipse(x, y + side, rx, ry), with: .color(camp ? Palette.tentSide : Palette.stopSide))
            let top = ellipse(x, y, rx, ry)
            context.fill(top, with: .color(camp ? Palette.goldTint : white))
            context.stroke(top, with: .color(Palette.hairline), lineWidth: s)
            context.draw(Text("\(number)").font(Typography.font(.cardTitle, size: font * s))
                            .foregroundStyle(camp ? Palette.goldText : Palette.inkSecondary), at: pt(x, y + 0.5))
        }
        if campSlot == .far {
            context.fill(rect(165, 370, 20, 3), with: .color(Palette.tentSide))
            context.fill(ellipse(175, 373, 10, 3.5), with: .color(Palette.tentSide))
            context.fill(ellipse(175, 370, 10, 3.5), with: .color(Palette.goldTint))
            let tent = SwiftUI.Path { shape in
            shape.move(to: pt(169, 370))
            shape.addLine(to: pt(175, 359))
            shape.addLine(to: pt(181, 370))
            shape.closeSubpath()
        }
            context.fill(tent, with: .color(Palette.gold))
            context.stroke(tent, with: .color(Palette.tentLine), style: StrokeStyle(lineWidth: 1.2 * s, lineJoin: .round))
            context.fill(ellipse(186, 367, 2.4, 2.4), with: .color(Palette.ember.opacity(0.9)))
        } else if front + 3 <= 60 {
            stop(175, 370, rx: 10, ry: 3.5, side: 3, number: front + 3, font: 5)
        }
        stop(150, 430, rx: 19, ry: 5.5, side: 4, number: front + 2, font: 8)
        stop(160, 500, rx: 30, ry: 8, side: 6, number: front + 1, font: 11)

        // Today's platform: gold and glowing, or in the path colour with a check once done.
        if frontDone {
            context.fill(rect(162, 600, 116, 12), with: .color(Palette.actionDeep(for: path)))
            context.fill(ellipse(220, 612, 58, 16), with: .color(Palette.actionDeep(for: path)))
            context.fill(ellipse(220, 600, 58, 16), with: .color(Palette.fill(for: path)))
            context.fill(ellipse(220, 598, 44, 11), with: .color(white.opacity(0.18)))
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
            let tent = SwiftUI.Path { shape in
            shape.move(to: pt(232, 598))
            shape.addLine(to: pt(250, 564))
            shape.addLine(to: pt(268, 598))
            shape.closeSubpath()
        }
            context.fill(tent, with: .color(Palette.gold))
            context.stroke(tent, with: .color(Palette.tentLine), style: StrokeStyle(lineWidth: 2 * s, lineJoin: .round))
            var flagPole = SwiftUI.Path(); flagPole.move(to: pt(250, 564)); flagPole.addLine(to: pt(250, 546))
            context.stroke(flagPole, with: .color(Palette.goldText), style: StrokeStyle(lineWidth: 2 * s, lineCap: .round))
            context.fill(SwiftUI.Path { shape in
            shape.move(to: pt(250, 546))
            shape.addLine(to: pt(261, 550))
            shape.addLine(to: pt(250, 554))
            shape.closeSubpath()
        }, with: .color(Palette.ember))
        }
    }
}

private struct AllStepsList: View {
    let model: AppModel
    let profile: Profile
    @State private var expanded: Int?
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    private var progress: PathProgress { profile.progress(for: profile.selectedPath) }
    private var openCamp: Int { expanded ?? progress.currentCamp }

    var body: some View {
        VStack(alignment: .leading, spacing: Metrics.medium) {
            ForEach(progress.camps) { camp in
                VStack(alignment: .leading, spacing: Metrics.small) {
                    Button {
                        withAnimation(reduceMotion ? nil : Motion.smooth) {
                            expanded = openCamp == camp.number ? 0 : camp.number
                        }
                    } label: {
                        HStack {
                            BrandGlyph(kind: camp.isSummit ? .summit : .camp)
                            VStack(alignment: .leading, spacing: Metrics.small) {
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
                .padding(Metrics.cardPadding)
                .background(camp.reached ? Palette.goldTint : Palette.card,
                            in: RoundedRectangle(cornerRadius: Metrics.cardRadius))
            }
        }
    }

    private func stepRow(_ step: Int) -> some View {
        let done = step <= progress.completedCount
        let current = step == progress.completedCount + 1
        let title = model.curriculum?.challenge(path: profile.selectedPath, day: step)?.title ?? "Step \(step)"
        return HStack(alignment: .top, spacing: Metrics.medium) {
            Image(systemName: done ? "checkmark.circle.fill" : current ? "circle.inset.filled" : "circle")
                .foregroundStyle(done ? Palette.action(for: profile.selectedPath) : Palette.inkSecondary)
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: Metrics.small) {
                Text("\(step). \(title)").typography(.body)
                Text(done ? "Completed" : current ? "Next step" : "Ahead").typography(.caption)
                    .foregroundStyle(Palette.inkSecondary)
            }
            Spacer()
        }
        .accessibilityElement(children: .combine)
    }
}

/// Pip's hop when a step is done: a squash, a jump, a settle.
private struct Hop {
    var lift: CGFloat = 0
    var stretch: CGFloat = 1
}

/// Eight small gold sparks that fly out from Pip once, then fade (DESIGN.md 8.3).
/// Camps get the bigger fireworks; a daily step gets only this.
private struct SparkBurst: View {
    let trigger: Int
    let size: CGFloat
    var body: some View {
        ZStack {
            ForEach(0..<8, id: \.self) { index in
                let angle = Angle.degrees(Double(index) * 45 - 90)
                SparkleShape()
                    .fill(Palette.gold)
                    .frame(width: size * (index.isMultiple(of: 2) ? 0.14 : 0.09),
                           height: size * (index.isMultiple(of: 2) ? 0.14 : 0.09))
                    .keyframeAnimator(initialValue: CGFloat(0), trigger: trigger) { spark, t in
                        spark
                            .offset(x: cos(angle.radians) * size * 0.5 * t, y: sin(angle.radians) * size * 0.5 * t)
                            .scaleEffect(t == 0 ? 0 : 1.2 - t * 0.6)
                            .opacity(t == 0 || t >= 1 ? 0.0 : 1.0 - Double(t) * Double(t))
                    } keyframes: { _ in
                        KeyframeTrack {
                            LinearKeyframe(0, duration: 0.24)
                            SpringKeyframe(1, duration: 0.70)
                        }
                    }
            }
        }
        .frame(width: size, height: size)
        .accessibilityHidden(true)
    }
}

/// A four-point sparkle, the spark mark without Pip's face.
struct SparkleShape: Shape {
    func path(in rect: CGRect) -> SwiftUI.Path {
        let c = CGPoint(x: rect.midX, y: rect.midY), r = min(rect.width, rect.height) / 2, w = r * 0.28
        var p = SwiftUI.Path()
        p.move(to: CGPoint(x: c.x, y: c.y - r))
        p.addQuadCurve(to: CGPoint(x: c.x + r, y: c.y), control: CGPoint(x: c.x + w, y: c.y - w))
        p.addQuadCurve(to: CGPoint(x: c.x, y: c.y + r), control: CGPoint(x: c.x + w, y: c.y + w))
        p.addQuadCurve(to: CGPoint(x: c.x - r, y: c.y), control: CGPoint(x: c.x - w, y: c.y + w))
        p.addQuadCurve(to: CGPoint(x: c.x, y: c.y - r), control: CGPoint(x: c.x - w, y: c.y - w))
        return p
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
    let today: Int?
    let entitled: Bool
    let onAllSteps: () -> Void
    @Environment(\.dismiss) private var dismiss
    @State private var camp = 1

    private let tips: [(String, String)] = [
        (String(localized: "Small counts"), String(localized: "Use the communication style that suits you. Private preparation counts when it is your chosen version.")),
        (String(localized: "Pick the moment"), String(localized: "Choose a setting that feels safe and ordinary, like a shop or a queue.")),
        (String(localized: "Notice, don't judge"), String(localized: "Afterwards, note one thing you noticed, not how well you did.")),
    ]

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: Metrics.medium + 2) {
                ScrollView(.horizontal) {
                    HStack(spacing: Metrics.small) {
                        ForEach(1...9, id: \.self) { number in
                            let reached = progress.completedCount >= min(number * 7, 60)
                            Button { camp = number } label: {
                                HStack(spacing: 4) {
                                    if reached { Image(systemName: "checkmark").font(.caption2.weight(.black)) }
                                    Text(number == 9 ? "Final stretch" : "Camp \(number)")
                                }
                                .typography(.label)
                                .padding(.horizontal, Metrics.medium).frame(minHeight: Metrics.minTapTarget)
                                .foregroundStyle(camp == number ? Palette.onAction : Palette.ink)
                                .background(camp == number ? Palette.action(for: path) : Palette.cardMuted, in: Capsule())
                            }
                            .buttonStyle(PressableButtonStyle())
                            .accessibilityAddTraits(camp == number ? .isSelected : [])
                        }
                    }
                }
                .scrollIndicators(.hidden)
                if camp != min(progress.currentCamp, 9) {
                    Button("Return to Pip") { camp = min(progress.currentCamp, 9) }
                        .buttonStyle(SecondaryFillStyle())
                }
                HStack(spacing: Metrics.medium) {
                    IconTile(kind: .tent, path: path)
                    VStack(alignment: .leading, spacing: 0) {
                        Text(status).typography(.caption).textCase(.uppercase).foregroundStyle(Palette.inkSecondary)
                        Text(names[safe: camp - 1] ?? "").typography(.title)
                    }
                }
                .accessibilityElement(children: .combine)
                VStack(spacing: 0) {
                    ForEach(camp * 7 - 6...min(camp * 7, 60), id: \.self) { number in
                        stepRow(number)
                        if number < min(camp * 7, 60) { Divider().padding(.leading, 44) }
                    }
                }
                .padding(.horizontal, Metrics.medium + 2)
                .background(Palette.card, in: RoundedRectangle(cornerRadius: Metrics.cardRadius))
                .overlay(RoundedRectangle(cornerRadius: Metrics.cardRadius).strokeBorder(Palette.hairline, lineWidth: 1))
                Eyebrow("What helps")
                ForEach(Array(tips.enumerated()), id: \.offset) { index, tip in
                    HStack(alignment: .top, spacing: Metrics.medium) {
                        Text("\(index + 1)").typography(.caption).foregroundStyle(Palette.action(for: path))
                            .frame(width: 26, height: 26).background(Palette.tint(for: path), in: Circle())
                        VStack(alignment: .leading, spacing: 2) {
                            Text(tip.0).typography(.label)
                            Text(tip.1).typography(.caption).foregroundStyle(Palette.inkSecondary)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                    }
                }
                Button("Got it") { dismiss() }
                    .buttonStyle(PrimaryFillStyle(path: path))
                    .padding(.top, Metrics.small)
                Button("All 60 steps", action: onAllSteps)
                    .typography(.button).foregroundStyle(Palette.inkSecondary)
                    .frame(maxWidth: .infinity, minHeight: Metrics.minTapTarget)
            }
            .padding(.horizontal, 22)
            .padding(.top, Metrics.large)
        }
        .foregroundStyle(Palette.ink)
        .background(Palette.card.ignoresSafeArea())
        .presentationDetents([.large])
        .presentationDragIndicator(.visible)
        .onAppear { camp = min(max(initial, 1), 9) }
    }

    private var status: String {
        let first = camp * 7 - 6, last = min(camp * 7, 60)
        if camp == 9 { return String(localized: "Final stretch · Steps 57–60") }
        if progress.completedCount >= last { return String(localized: "Camp \(camp) · Reached") }
        if progress.completedCount >= first - 1 { return String(localized: "Camp \(camp) · Steps \(first)–\(last) · Now") }
        return String(localized: "Camp \(camp) · Steps \(first)–\(last) · Preview")
    }

    private func stepRow(_ number: Int) -> some View {
        let done = number <= progress.completedCount
        let current = number == progress.completedCount + 1
        let availability = today.map { progress.availability(today: $0, entitled: entitled) }
        let state: LocalizedStringKey = done ? "Done" : !current ? "Coming up"
            : availability == .ready ? "Today" : availability == .completeToday ? "Tomorrow"
            : availability == .locked ? "Pro step" : "Next step"
        return HStack(spacing: Metrics.medium) {
            ZStack {
                if done {
                    Circle().fill(Palette.fill(for: path))
                    Image(systemName: "checkmark").font(.caption2.weight(.black)).foregroundStyle(Palette.onAction)
                } else {
                    Circle().strokeBorder(current ? Palette.gold : Palette.hairline, lineWidth: current ? 2.5 : 1.5)
                    Text("\(number)").typography(.caption).foregroundStyle(Palette.inkSecondary)
                }
            }
            .frame(width: 30, height: 30)
            Text(titles[safe: number - 1] ?? "").typography(.label)
                .foregroundStyle(done || current ? Palette.ink : Palette.inkSecondary)
            Spacer(minLength: 0)
            if current { Text(state).typography(.caption).foregroundStyle(Palette.goldText) }
        }
        .frame(minHeight: 50)
        .accessibilityElement(children: .combine)
        .accessibilityValue(Text(state))
    }
}

/// Mockup 25, once: after the very first step, hold Pip to light the first spark (or just
/// continue). The ring fills while held; Reduce Motion lights it at once.
private struct FirstSparkView: View {
    let path: Path
    let completed: Int
    @Environment(\.dismiss) private var dismiss
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var holding = false
    @State private var lit = false

    var body: some View {
        VStack(spacing: 14) {
            Text("Step 1 done").typography(.caption).textCase(.uppercase).tracking(0.5)
                .foregroundStyle(Palette.goldText)
                .padding(.top, Metrics.large * 2)
            Text(lit ? "Your first spark is lit" : "Light your first spark")
                .typography(.display).multilineTextAlignment(.center)
                .accessibilityAddTraits(.isHeader)
            Text("Every step you take makes Pip a little brighter. This one's the first.")
                .typography(.body).foregroundStyle(Palette.inkSecondary).multilineTextAlignment(.center)
            ZStack {
                Circle().stroke(Palette.pipLight, lineWidth: 5)
                Circle().trim(from: 0, to: lit || holding ? 1 : 0)
                    .stroke(Palette.gold, style: StrokeStyle(lineWidth: 5, lineCap: .round))
                    .rotationEffect(.degrees(-90))
                PipView(size: 170, mood: lit ? .celebrating : .happy)
                    .scaleEffect(lit && !reduceMotion ? 1.08 : 1)
                SparkBurst(trigger: lit ? 1 : 0, size: 230)
            }
            .frame(width: 220, height: 220)
            .padding(.top, Metrics.small)
            .onLongPressGesture(minimumDuration: Motion.holdDuration) {
                light()
            } onPressingChanged: { pressing in
                guard !lit else { return }
                withAnimation(pressing ? Motion.hold : Motion.release) { holding = pressing }
            }
            .accessibilityElement()
            .accessibilityLabel(lit ? "Pip, lit" : "Pip")
            .accessibilityHint(lit ? "" : "Touch and hold to light your first spark")
            .accessibilityAction(named: "Light the spark") { light() }
            .haptic(.success, trigger: lit) { _, new in new }
            Text(lit ? "That counts. See you on the trail." : "Hold Pip to light it · or just tap Continue")
                .typography(.caption).foregroundStyle(Palette.goldText)
            Spacer(minLength: 0)
            HStack(spacing: Metrics.small) {
                stat("1 step", "of courage")
                stat("\(max(0, 7 - completed)) to go", "until Camp 1")
            }
            HStack(spacing: Metrics.small) {
                ShareLink(item: String(localized: "I took my first step on BoldShift.")) {
                    BrandIcon(kind: .backup, size: 22, showsAccent: false)
                        .foregroundStyle(Palette.action(for: path))
                        .frame(width: 54, height: 54)
                        .background(Palette.card, in: RoundedRectangle(cornerRadius: Metrics.buttonRadius))
                }
                .accessibilityLabel("Share")
                Button("Continue") { dismiss() }
                    .buttonStyle(PrimaryFillStyle(path: path))
            }
        }
        .padding(.horizontal, 22)
        .padding(.bottom, Metrics.small)
        .foregroundStyle(Palette.ink)
        .background(LinearGradient(colors: [Palette.skyTop, Palette.goldTint], startPoint: .top, endPoint: .bottom).ignoresSafeArea())
    }

    private func light() {
        guard !lit else { return }
        withAnimation(reduceMotion ? Motion.crossFade : Motion.celebrate) { lit = true; holding = false }
    }

    private func stat(_ value: LocalizedStringKey, _ label: LocalizedStringKey) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(value).typography(.title)
            Text(label).typography(.caption).foregroundStyle(Palette.inkSecondary)
        }
        .padding(.horizontal, Metrics.medium).padding(.vertical, 10)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Palette.card, in: RoundedRectangle(cornerRadius: Metrics.chipCardRadius))
    }
}

/// Mockup 36: the biggest celebration. Pip on the peak at sunrise, the climb in numbers,
/// then share it, start another path or keep practising.
private struct SummitView: View {
    let model: AppModel
    let profile: Profile
    let onPractice: () -> Void
    @Environment(\.dismiss) private var dismiss
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var burst = 0
    private var path: Path { profile.selectedPath }
    private var progress: PathProgress { profile.progress(for: path) }
    private var days: Int { Set(progress.completions.map(\.dayOrdinal)).count }
    private var nextPath: Path? { Path.allCases.first { $0 != path && profile.progress(for: $0).completedCount < 60 } }

    var body: some View {
        VStack(spacing: Metrics.medium) {
            VStack(spacing: Metrics.tight) {
                Text("\(path.title) · Step 60").typography(.caption).textCase(.uppercase).tracking(0.5)
                    .foregroundStyle(Palette.goldText)
                Text("Summit reached.").typography(.display).accessibilityAddTraits(.isHeader)
            }
            .padding(.top, Metrics.large)
            GeometryReader { geometry in
                let w = geometry.size.width, h = geometry.size.height
                let peak = CGPoint(x: w / 2, y: h * 0.42)
                let pip = min(150, h * 0.42)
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
                        context.fill(snow, with: .color(Palette.card))
                        var near = SwiftUI.Path()
                        near.move(to: CGPoint(x: 0, y: h * 0.9)); near.addLine(to: CGPoint(x: w * 0.3, y: h * 0.8))
                        near.addLine(to: CGPoint(x: w * 0.65, y: h * 0.88)); near.addLine(to: CGPoint(x: w, y: h * 0.8))
                        near.addLine(to: CGPoint(x: w, y: h)); near.addLine(to: CGPoint(x: 0, y: h))
                        context.fill(near, with: .color(Palette.snowNear))
                    }
                    PipView(size: pip, mood: .celebrating)
                        .background { SparkBurst(trigger: burst, size: pip * 1.6) }
                        .position(x: peak.x, y: peak.y - pip * 0.37)
                }
            }
            .mask(LinearGradient(stops: [.init(color: Palette.ink, location: 0.75), .init(color: Palette.ink.opacity(0), location: 1)],
                                 startPoint: .top, endPoint: .bottom))
            .padding(.horizontal, -22)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .accessibilityHidden(true)
            Text("Sixty steps of courage, one at a time. Look how far you've come.")
                .typography(.body).foregroundStyle(Palette.inkSecondary).multilineTextAlignment(.center)
            HStack(spacing: Metrics.small) {
                stat("60", "sparks")
                stat("8", "camps")
                stat("\(days)", days == 1 ? "day" : "days")
            }
            ShareLink(item: String(localized: "I reached the summit of \(path.title) on BoldShift: 60 steps of courage.")) {
                Text("Share your summit")
            }
            .buttonStyle(PrimaryFillStyle(path: path))
            if let nextPath {
                Button("Start \(nextPath.title)") {
                    Task { await model.select(nextPath) }
                    dismiss()
                }
                .buttonStyle(SecondaryFillStyle())
            }
            Button("Keep practising this path") { dismiss(); onPractice() }
                .typography(.button).foregroundStyle(Palette.inkSecondary)
                .frame(maxWidth: .infinity, minHeight: Metrics.minTapTarget)
        }
        .padding(.horizontal, 22)
        .padding(.bottom, Metrics.small)
        .foregroundStyle(Palette.ink)
        .background(LinearGradient(colors: [Palette.sunrise, Palette.goldTint, Palette.ground], startPoint: .top, endPoint: .bottom).ignoresSafeArea())
        .haptic(.success, trigger: burst) { _, new in new > 0 }
        .task {
            guard !reduceMotion else { return }
            do { try await Task.sleep(for: .seconds(0.4)) } catch { return }
            burst += 1
        }
    }

    private func stat(_ value: String, _ label: LocalizedStringKey) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(value).typography(.title)
            Text(label).typography(.caption).foregroundStyle(Palette.inkSecondary)
        }
        .padding(.horizontal, Metrics.medium).padding(.vertical, 10)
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
