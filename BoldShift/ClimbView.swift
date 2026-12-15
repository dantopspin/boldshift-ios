import StoreKit
import SwiftUI

struct ClimbView: View {
    let model: AppModel
    let profile: Profile
    /// Opens the Practice tab, from the "next step tomorrow" card.
    var onPractice: () -> Void = {}
    private enum ViewMode: String, CaseIterable { case trail = "Trail", map = "Map" }
    @State private var mode: ViewMode = .trail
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
    @State private var sheet: ClimbSheet?
    private func flag(_ value: ClimbSheet) -> Binding<Bool> {
        Binding(get: { sheet?.id == value.id }, set: { shown in
            if shown { sheet = value } else if sheet?.id == value.id { sheet = nil }
        })
    }
    private var showingStep: Bool { get { sheet?.id == "step" } nonmutating set { flag(.step).wrappedValue = newValue } }
    private var showingSteps: Bool { get { sheet?.id == "steps" } nonmutating set { flag(.steps).wrappedValue = newValue } }
    private var showingPro: Bool { get { sheet?.id == "pro" } nonmutating set { flag(.pro).wrappedValue = newValue } }
    private var showingJournal: Bool { get { sheet?.id == "journal" } nonmutating set { flag(.journal).wrappedValue = newValue } }
    private var noteTarget: ReflectionTarget? {
        get { if case .note(let target) = sheet { target } else { nil } }
        nonmutating set { sheet = newValue.map { .note($0) } }
    }
    @State private var stepSheetHeight: CGFloat = 0
    /// Top of the bottom card in window space; the trail keeps Pip above it.
    @State private var panelTop: CGFloat = .infinity
    /// "path-day" of the completion card the user closed with Done (mockup 17 replaces it).
    @AppStorage("climb.closedCompletion") private var closedCompletion = ""
    /// +1 each time a step is completed on this path; drives the one celebration (DESIGN.md 8.3).
    @State private var celebration = 0
    /// The one-time "Light your first spark" moment after the very first step (mockup 25).
    @State private var showingFirstSpark = false
    /// Mockup 36: the summit, once when it's reached and from the summit card after.
    @State private var showingSummit = false
    /// "Rehearse it with Pip first": the step sheet closes, then the rehearsal opens full screen;
    /// "Go to today's step" at its end reopens the step.
    @State private var rehearseAfterSheet = false
    @State private var showingRehearsal = false
    @State private var stepAfterRehearsal = false
    /// The opening line chosen in that rehearsal, shown on the step until it's done. Memory only.
    @State private var practisedLine: String?
    private var rehearsalCover: some View {
        let next = model.next(for: profile)
        let today: (number: Int, title: String)? = next.map { (number: $0.day, title: $0.title) }
        return NavigationStack {
            RehearsalView(situation: rehearsalSituation, path: path, today: today,
                          onGoToStep: { stepAfterRehearsal = true },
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
    /// The app version Apple's rating prompt was last requested in: at most once per version.
    @AppStorage("review.askedVersion") private var reviewAskedVersion = ""
    @Environment(\.requestReview) private var requestReview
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
        .haptic(.success, trigger: completionFeedback) { old, new in
            old.path == new.path && new.count == old.count + 1
        }
        .onChange(of: completionFeedback) { old, new in
            if old.path == new.path && new.count == old.count + 1 {
                celebration += 1
                practisedLine = nil
                if new.count % 7 == 0 && new.count <= 56 { campCelebration += 1 }
                // A proud moment, never the Camp 1 free limit: Apple decides whether it shows.
                if new.count >= 14 && (new.count % 7 == 0 || new.count == 60) { askForReview() }
                if new.count == 60 {
                    Task {
                        do { try await Task.sleep(for: .seconds(1.2)) } catch { return }
                        showingSummit = true
                    }
                }
                let total = Path.allCases.reduce(0) { $0 + profile.progress(for: $1).completedCount }
                if total == 1 && !firstSparkShown {
                    firstSparkShown = true
                    Task {
                        do { try await Task.sleep(for: .seconds(1.1)) } catch { return }
                        showingFirstSpark = true
                    }
                }
            }
        }
        .fullScreenCover(isPresented: $showingRehearsal, onDismiss: {
            if stepAfterRehearsal { stepAfterRehearsal = false; showingStep = true }
        }) { rehearsalCover }
        .sheet(item: $sheet, onDismiss: {
            if rehearseAfterSheet { rehearseAfterSheet = false; showingRehearsal = true }
        }) { current in
            switch current {
            case .pro: ProView(purchases: model.purchases, path: path, completed: progress.completedCount)
            case .camp(let number):
                CampGuide(progress: progress, path: path, initial: number, names: campNames, titles: stepTitles) {
                    sheet = .steps
                }
            case .step: stepSheet
            case .note(let target): ReflectionEditor(model: model, target: target)
            case .journal:
                NavigationStack {
                    JournalView(model: model)
                        .toolbar { ToolbarItem(placement: .confirmationAction) { Button("Done") { sheet = nil } } }
                }
            case .steps:
                NavigationStack {
                    ScrollView { JourneyMap(model: model, profile: profile).padding(Metrics.pageInset) }
                        .brandPage()
                        .navigationTitle("All steps")
                        .navigationBarTitleDisplayMode(.inline)
                        .toolbar { ToolbarItem(placement: .confirmationAction) { Button("Done") { sheet = nil } } }
                }
            }
        }
    }

    @ViewBuilder private var stepSheet: some View {
        if let today = model.day(for: profile), let challenge = model.next(for: profile) {
            // The sheet fits its content (DynamicHeightSheet pattern): no dead space
            // under the buttons; it only scrolls when the content is taller than the screen.
            ScrollView {
                ChallengeCard(model: model, challenge: challenge, progress: progress,
                              preference: profile.preference, today: today,
                              practisedLine: practisedLine,
                              onClose: { sheet = nil },
                              onRehearse: {
                                  rehearseAfterSheet = true
                                  sheet = nil
                              })
                    .padding(.horizontal, Metrics.pageInset)
                    .padding(.top, Metrics.large)
                    .padding(.bottom, Metrics.small)
                    .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { stepSheetHeight = $0 }
            }
            .scrollBounceBehavior(.basedOnSize)
            .background(Palette.card)
            .floatingSheetStyle()
            .presentationDetents(stepSheetHeight > 0 ? [.height(stepSheetHeight)] : [.large])
            .presentationDragIndicator(.visible)
        }
    }

    private var stepTitles: [String] { model.curriculum?.ordered(path).map(\.title) ?? [] }

    private func celebrationShowing(today: Int?) -> Bool {
        guard let today, progress.completions.last?.dayOrdinal == today else { return false }
        return closedCompletion != "\(path.rawValue)-\(today)"
    }

    private var campNames: [String] {
        (1...8).map { model.curriculum?.campName(path: path, number: $0) ?? "" }
    }

    private func screen(today: Int?) -> some View {
        ZStack(alignment: .top) {
            Palette.skyTop.ignoresSafeArea()
            // Full-bleed trail behind the title and the bars, as in the mockup.
            JourneyCamera(progress: progress, path: path, today: today, overview: mode == .map, campNames: campNames,
                          stepTitles: stepTitles, celebration: celebration,
                          pipResting: today.map { closedCompletion == "\(path.rawValue)-\($0)"
                              && progress.completions.last?.dayOrdinal == $0 } ?? false,
                          floor: panelTop,
                          campLimit: today.map { progress.availability(today: $0, entitled: model.purchases.hasPro) == .locked } ?? false)
            ScreenTitle(LocalizedStringKey(path.title), subtitle: subtitle) { viewToggle }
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
        .coachMarks(active: progress.completedCount >= 1 && mode == .trail && sheet == nil && !showingFirstSpark
                    && !celebrationShowing(today: today) && tipsKey == tipsAllowedFor, seen: $seenTips)
        .onAppear { tipsAllowedFor = tipsKey }
        .fullScreenCover(isPresented: $showingFirstSpark) {
            FirstSparkView(path: path, completed: progress.completedCount)
        }
        .fullScreenCover(isPresented: $showingSummit) {
            SummitView(model: model, profile: profile, onPractice: onPractice)
        }
    }

    /// Two icon segments in one pill (DESIGN.md 6.3).
    private var viewToggle: some View {
        HStack(spacing: 2) {
            ForEach(ViewMode.allCases, id: \.self) { value in
                let on = mode == value
                Button {
                    mode = value
                } label: {
                    BrandIcon(kind: value == .trail ? .trail : .map, size: 18, showsAccent: false)
                        .foregroundStyle(on ? Palette.onAction : Palette.inkSecondary)
                        .frame(width: Metrics.minTapTarget, height: 34)
                        .background(on ? Palette.action(for: path) : .clear, in: Capsule())
                        // The whole capsule is tappable even when it isn't filled.
                        .contentShape(Capsule())
                }
                .buttonStyle(.plain)
                .accessibilityLabel(value == .trail ? "Trail view" : "Map view")
                .accessibilityAddTraits(on ? .isSelected : [])
            }
        }
        .padding(3)
        .background(Palette.card.opacity(0.94), in: Capsule())
        .shadow(color: Palette.ink.opacity(0.08), radius: 5, y: 2)
        .coachMark(CoachMark(id: "toggle", order: 1, title: String(localized: "Two ways to see your climb"),
                             message: String(localized: "Trail shows today's step up close. Map shows all eight camps and the summit.")))
    }

    @ViewBuilder private func bottomPanel(today: Int?) -> some View {
        if let today {
            if mode == .map {
                // Mockup 27: the map's banner opens the current camp's guide.
                let camp = min(progress.completedCount / 7 + 1, 8)
                BarCard {
                    IconTile(kind: .tent, path: path)
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Camp \(camp) · Steps \(camp * 7 - 6)–\(camp * 7)").typography(.caption)
                            .textCase(.uppercase).foregroundStyle(Palette.inkSecondary)
                        Text(campName ?? path.title).typography(.cardTitle).lineLimit(1)
                    }
                    Spacer(minLength: 0)
                    BarButton(title: String(localized: "Guide"), path: path) { sheet = .camp(camp) }
                }
            } else {
                challengeSection(today: today)
            }
        } else {
            BarCard { Text("Today's date couldn't be worked out. Your progress is safe.").typography(.body) }
        }
    }

    @ViewBuilder private func challengeSection(today: Int) -> some View {
        switch progress.availability(today: today, entitled: model.purchases.hasPro) {
        case .summit:
            if progress.completions.last?.dayOrdinal == today && !closedCompletion.hasSuffix("-\(today)") { completionCard } else {
                BarCard {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("All 8 camps · Step 60").typography(.caption).textCase(.uppercase).foregroundStyle(Palette.goldText)
                        Text("60 steps of courage").typography(.cardTitle).lineLimit(1)
                    }
                    Spacer(minLength: 0)
                    BarButton(title: String(localized: "Celebrate"), path: path) { showingSummit = true }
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
                Text("Camp 1 reached · \(progress.completedCount) steps of courage")
                    .typography(.caption).textCase(.uppercase).tracking(0.5).foregroundStyle(Palette.goldText)
                    .fixedSize(horizontal: false, vertical: true)
                Text("You made it to Camp 1.").typography(.title).fixedSize(horizontal: false, vertical: true)
                Text("The trail goes on to the summit: \(60 - progress.completedCount) more steps, on every path, with BoldShift Pro. Your sparks and journal stay yours either way.")
                    .typography(.body).foregroundStyle(Palette.inkSecondary).fixedSize(horizontal: false, vertical: true)
                momentButtons {
                    Button("Practise for free", action: onPractice).buttonStyle(SecondaryFillStyle())
                } primary: {
                    Button("Keep climbing") { showingPro = true }.buttonStyle(PrimaryFillStyle(path: path))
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
                        Button("See versions") { showingStep = true }.buttonStyle(SecondaryFillStyle())
                    } primary: {
                        Button(gentle ? "Start gently" : "Start") {
                            if gentle { Task { await model.begin(challenge, variant: .gentle) } } else { showingStep = true }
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
                        Text(challenge.title).typography(.cardTitle).lineLimit(1).minimumScaleFactor(0.85)
                        // Daily time 2 minutes (or a recent "too hard") makes gentle the suggestion.
                        let suggestsGentle = challenge.supports(.gentle)
                            && progress.recommendation(today: today, preference: profile.preference) == .gentle
                        Button(active != nil ? "Change or stop"
                               : suggestsGentle ? "Gentle version suggested"
                               : challenge.supports(.gentle) ? "Gentle version available" : "See details") {
                            showingStep = true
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
                        BarButton(title: String(localized: "I did it"), path: path) { Task { await model.complete(challenge) } }
                    } else {
                        BarButton(title: String(localized: "Start"), path: path) { showingStep = true }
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
                    Text(next ?? String(localized: "Your next step")).typography(.cardTitle).lineLimit(1)
                }
            }
            Text("One step a day keeps it light. Want to practise in the meantime?")
                .typography(.body).foregroundStyle(Palette.inkSecondary)
                .fixedSize(horizontal: false, vertical: true)
            HStack(spacing: Metrics.small) {
                Button("Open journal") { showingJournal = true }
                    .buttonStyle(SecondaryFillStyle())
                Button("Practise now", action: onPractice)
                    .buttonStyle(PrimaryFillStyle(path: path))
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

    private func askForReview() {
        let version = Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? ""
        guard reviewAskedVersion != version else { return }
        reviewAskedVersion = version
        Task {
            do { try await Task.sleep(for: .seconds(3)) } catch { return }
            requestReview()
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
            // It shares the screen with the trail and tab bar: past this size the buttons fall off screen.
            .dynamicTypeSize(...DynamicTypeSize.accessibility1)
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
                HStack(spacing: Metrics.small) {
                    ForEach([DifficultyRating.easy, .right, .hard], id: \.self) { rating in
                        let on = last.rating == rating
                        Button {
                            Task { await model.rate(path: path, id: last.challengeID, rating: rating) }
                        } label: {
                            Text(rating == .easy ? "Too easy" : rating == .right ? "Just right" : "Too hard")
                                .typography(.caption)
                                .lineLimit(1).minimumScaleFactor(0.8)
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
                HStack(spacing: Metrics.small) {
                    Button(last.reflection == nil ? "Add a note" : "Edit note") {
                        noteTarget = ReflectionTarget(path: path, completion: last)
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
    var body: some View {
        HStack(spacing: Metrics.medium) { content }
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
                    onClose()
                    Task { await model.complete(challenge) }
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
                    let variant = selection
                    Task { await model.begin(challenge, variant: variant) }
                    onClose()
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
    let overview: Bool
    var campNames: [String] = []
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
                .scaleEffect(overview && !reduceMotion ? Metrics.cameraFarScale : 1)
                .opacity(overview ? 0 : 1)
            CampOverview(progress: progress, path: path, names: campNames)
                .aspectRatio(Metrics.mapAspect, contentMode: .fit)
                .frame(maxHeight: .infinity, alignment: .bottom)
                .padding(.top, Metrics.sceneTop)
                .scaleEffect(!overview && !reduceMotion ? Metrics.cameraNearScale : 1)
                .opacity(overview ? 1 : 0)
        }
        .animation(reduceMotion ? Motion.crossFade : Motion.camera, value: overview)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(overview ? "Map of eight camps and the summit" : "Trail")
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

/// From above: the whole climb as one lit mountain with switchbacks, eight
/// camps and the summit (DESIGN.md 6.2). Light comes from the sun, top right,
/// so the right-hand face is the lit one.
private struct CampOverview: View {
    let progress: PathProgress
    let path: Path
    var names: [String] = []

    private static let points: [CGPoint] = [
        CGPoint(x: 0.20, y: 0.76), CGPoint(x: 0.74, y: 0.70), CGPoint(x: 0.30, y: 0.63), CGPoint(x: 0.68, y: 0.56),
        CGPoint(x: 0.36, y: 0.49), CGPoint(x: 0.62, y: 0.43), CGPoint(x: 0.42, y: 0.37), CGPoint(x: 0.56, y: 0.31),
        CGPoint(x: 0.49, y: 0.23)
    ]

    var body: some View {
        Canvas { context, size in
            let w = size.width, h = size.height
            func at(_ x: CGFloat, _ y: CGFloat) -> CGPoint { CGPoint(x: x * w, y: y * h) }
            context.fill(SwiftUI.Path(CGRect(origin: .zero, size: size)), with: .linearGradient(
                Gradient(colors: [Palette.skyTop, Palette.skyBottom]), startPoint: .zero, endPoint: CGPoint(x: 0, y: h)))
            let sun = w * 0.11
            context.fill(SwiftUI.Path(ellipseIn: CGRect(x: w * 0.84 - sun, y: h * 0.15 - sun, width: sun * 2, height: sun * 2)),
                         with: .color(Palette.sun))
            func poly(_ pts: [CGPoint]) -> SwiftUI.Path {
                var path = SwiftUI.Path(); path.move(to: pts[0]); for pt in pts.dropFirst() { path.addLine(to: pt) }; path.closeSubpath(); return path
            }
            context.fill(poly([at(-0.1, 0.62), at(0.12, 0.44), at(0.28, 0.56), at(0.40, 0.62)]), with: .color(Palette.ridgeFar))
            context.fill(poly([at(0.62, 0.60), at(0.86, 0.40), at(1.1, 0.56)]), with: .color(Palette.ridgeFar))
            context.fill(poly([at(0.49, 0.16), at(-0.15, 1.0), at(0.49, 1.0)]), with: .color(Palette.ridgeNear))
            context.fill(poly([at(0.49, 0.16), at(1.15, 1.0), at(0.49, 1.0)]), with: .color(Palette.ridgeFar))
            context.fill(poly([at(0.49, 0.16), at(0.445, 0.205), at(0.47, 0.198), at(0.49, 0.215), at(0.51, 0.197), at(0.535, 0.205)]),
                         with: .color(Palette.card))

            let pts = [at(0.12, 0.84)] + Self.points.map { at($0.x, $0.y) }
            var route = SwiftUI.Path(); route.move(to: pts[0]); for pt in pts.dropFirst() { route.addLine(to: pt) }
            let road = StrokeStyle(lineWidth: w * 0.042, lineCap: .round, lineJoin: .round)
            context.stroke(route.offsetBy(dx: 0, dy: 3), with: .color(Palette.roadCurb), style: road)
            context.stroke(route, with: .color(Palette.card), style: road)
            let reached = progress.camps.filter { $0.reached && !$0.isSummit }.count
            var walked = SwiftUI.Path(); walked.move(to: pts[0])
            for index in 0..<min(reached, 8) { walked.addLine(to: pts[index + 1]) }
            context.stroke(walked, with: .color(Palette.fill(for: path)), style: StrokeStyle(lineWidth: 3.5, lineCap: .round, lineJoin: .round))

            let current = progress.reachedSummit ? 9 : progress.currentCamp
            for (index, camp) in progress.camps.enumerated() where index < 9 {
                let center = pts[index + 1]
                let rx = w * (0.05 - CGFloat(index) * 0.0028), ry = rx * 0.42
                let isCurrent = camp.number == current
                let top = camp.reached ? Palette.gold : isCurrent ? Palette.fill(for: path) : Palette.card
                let side = camp.reached ? Palette.goldText : isCurrent ? Palette.action(for: path) : Palette.hairline
                var body = SwiftUI.Path()
                body.addRect(CGRect(x: center.x - rx, y: center.y, width: rx * 2, height: 5))
                body.addEllipse(in: CGRect(x: center.x - rx, y: center.y + 5 - ry, width: rx * 2, height: ry * 2))
                context.fill(body, with: .color(side))
                context.fill(SwiftUI.Path(ellipseIn: CGRect(x: center.x - rx, y: center.y - ry, width: rx * 2, height: ry * 2)), with: .color(top))
                if camp.isSummit {
                    var flag = SwiftUI.Path()
                    flag.move(to: center); flag.addLine(to: CGPoint(x: center.x, y: center.y - 24))
                    context.stroke(flag, with: .color(Palette.goldText), style: StrokeStyle(lineWidth: 2, lineCap: .round))
                    context.fill(poly([CGPoint(x: center.x, y: center.y - 24), CGPoint(x: center.x + 13, y: center.y - 19.5),
                                       CGPoint(x: center.x, y: center.y - 15)]), with: .color(Palette.gold))
                } else if !isCurrent {
                    let tent = poly([CGPoint(x: center.x - 7, y: center.y + 1), CGPoint(x: center.x, y: center.y - 12),
                                     CGPoint(x: center.x + 7, y: center.y + 1)])
                    context.fill(tent, with: .color(camp.reached ? Palette.goldTint : Palette.card))
                    context.stroke(tent, with: .color(camp.reached ? Palette.goldText : Palette.disabledMark),
                                   style: StrokeStyle(lineWidth: 1.6, lineJoin: .round))
                }
                // Two labels at most besides the summit: where Pip is and the next camp.
                guard camp.isSummit || camp.number == current || camp.number == current + 1 else { continue }
                let title = camp.isSummit ? String(localized: "Summit") : (index < names.count && !names[index].isEmpty ? names[index] : String(localized: "Camp \(camp.number)"))
                var label = context.resolve(Text(title).font(.caption2.weight(.bold)))
                label.shading = .color(isCurrent ? Palette.ink : camp.reached ? Palette.goldText : Palette.inkSecondary)
                let textSize = label.measure(in: CGSize(width: w * 0.42, height: 40))
                let left = center.x > w * 0.5
                let x = left ? center.x - rx - 8 - textSize.width : center.x + rx + 8
                let chip = CGRect(x: x - 6, y: center.y - textSize.height / 2 - 3, width: textSize.width + 12, height: textSize.height + 6)
                context.fill(SwiftUI.Path(roundedRect: chip, cornerRadius: Metrics.labelRadius), with: .color(Palette.card.opacity(0.92)))
                context.draw(label, in: CGRect(origin: CGPoint(x: x, y: chip.minY + 3), size: textSize))
            }
            if let pip = context.resolveSymbol(id: 0) {
                let center = pts[min(current, 9)]
                context.draw(pip, at: CGPoint(x: center.x, y: center.y - 18))
            }
        } symbols: {
            PipView(size: 46, glow: false, idle: false).tag(0)
        }
        .dynamicTypeSize(.large)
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
                    PipView(size: 68 * k * s, mood: pipResting ? .resting : pipMood)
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
                           svg: (String) -> SwiftUI.Path, pt: (CGFloat, CGFloat) -> CGPoint, s: CGFloat) {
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
                context.fill(svg("M\(x) \(y - h) L\(x + w / 2) \(y - h * 0.35) L\(x + w * 0.3) \(y - h * 0.35) L\(x + w * 0.6) \(y) L\(x - w * 0.6) \(y) L\(x - w * 0.3) \(y - h * 0.35) L\(x - w / 2) \(y - h * 0.35)Z"),
                             with: .color(Palette.pine))
                context.fill(svg("M\(x) \(y - h) L\(x - w / 2) \(y - h * 0.35) L\(x - w * 0.3) \(y - h * 0.35) L\(x - w * 0.6) \(y) L\(x) \(y)Z"),
                             with: .color(Palette.pineLight.opacity(0.55)))
            }
        case .alpine:
            for (x, y, rx, ry) in [(40, 560, 30, 7), (350, 580, 34, 8), (60, 700, 40, 9), (345, 720, 44, 10), (110, 420, 22, 4), (280, 430, 26, 5)] as [(CGFloat, CGFloat, CGFloat, CGFloat)] {
                context.fill(ellipse(x, y, rx, ry), with: .color(Palette.card.opacity(0.9)))
            }
            context.fill(svg("M150 245 L120 300 L180 300Z M262 250 L240 290 L290 290Z"), with: .color(Palette.card.opacity(0.85)))
        }
    }

    // MARK: Drawing

    private func draw(_ context: GraphicsContext, size: CGSize, s: CGFloat, oy: CGFloat) {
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
        let white = Palette.card

        // Sky, sun and three ridges with haze between them.
        context.fill(full, with: .linearGradient(Gradient(colors: [Palette.skyTop, Palette.skyBottom]),
                                                 startPoint: .zero, endPoint: pt(0, 844)))
        context.fill(ellipse(292, 200, 90, 90), with: .radialGradient(
            Gradient(stops: [.init(color: Palette.sun, location: 0), .init(color: Palette.sun.opacity(0.7), location: 0.45),
                             .init(color: Palette.sun.opacity(0), location: 1)]),
            center: pt(292, 200), startRadius: 0, endRadius: 90 * s))
        context.fill(svg("M-20 300 L40 262 L80 278 L130 240 L170 256 L210 226 L262 250 L320 220 L410 262 L410 380 L-20 380Z"),
                     with: .color(ridges[0]))
        context.fill(svg("M-20 340 L40 290 L95 312 L150 245 L200 168 L252 236 L300 262 L352 232 L410 286 L410 400 L-20 400Z"),
                     with: .color(ridges[1]))
        context.fill(svg("M200 168 L184 196 L193 191 L200 202 L208 190 L217 196Z M150 245 L141 260 L147 257 L152 263 L157 256Z"),
                     with: .color(white))
        let haze = [Gradient.Stop(color: white.opacity(0), location: 0), .init(color: white.opacity(0.75), location: 1)]
        context.fill(rect(0, 230, 390, 170), with: vertical(230, 400, haze))
        context.fill(svg("M-20 392 L60 338 L140 366 L200 330 L262 356 L332 326 L410 366 L410 1300 L-20 1300Z"),
                     with: .color(ridges[2]))
        var hazy = context
        hazy.opacity = 0.6
        hazy.fill(rect(0, 330, 390, 120), with: vertical(330, 450, haze))
        context.fill(svg("M-20 1300 L-20 438 C40 428 100 452 140 488 C118 600 92 720 50 900 L40 1300Z"), with: .color(ridges[3]))
        context.fill(svg("M410 1300 L410 446 C350 436 290 462 252 490 C300 590 340 720 370 900 L380 1300Z"), with: .color(ridges[3]))
        drawBiome(context, ellipse: ellipse, svg: { svg($0) }, pt: pt, s: s)
        for (x, y, rx, ry) in [(70, 300, 38, 8), (90, 292, 18, 8), (338, 320, 30, 7), (352, 314, 14, 6)] as [(CGFloat, CGFloat, CGFloat, CGFloat)] {
            context.fill(ellipse(x, y, rx, ry), with: .color(white.opacity(0.85)))
        }

        // The summit flag, always there.
        context.fill(ellipse(200, 156, 18, 18), with: .color(Palette.pipGlow.opacity(0.5)))
        var pole = SwiftUI.Path(); pole.move(to: pt(200, 168)); pole.addLine(to: pt(200, 144))
        context.stroke(pole, with: .color(Palette.goldText), style: StrokeStyle(lineWidth: 2 * s, lineCap: .round))
        context.fill(svg("M200 144 L212 148.5 L200 153Z"), with: .color(Palette.gold))

        // The road: curb, surface, the walked part and today's warm light.
        let road = "M80 1300 L80 900 C92.5 825.0 142.0 741.7 155 700 C168.0 658.3 163.8 633.3 158 600 C152.2 566.7 125.7 528.3 120 500 C114.3 471.7 117.5 451.7 124 430 C130.5 408.3 148.7 388.3 159 370 C169.3 351.7 180.0 334.2 186 320 C192.0 305.8 193.0 298.3 195 285 C197.0 271.7 197.5 247.5 198 240 L202 240 C202.5 247.5 204.7 271.7 205 285 C205.3 298.3 206.3 305.8 204 320 C201.7 334.2 195.7 351.7 191 370 C186.3 388.3 174.5 408.3 176 430 C177.5 451.7 182.3 471.7 200 500 C217.7 528.3 261.2 566.7 282 600 C302.8 633.3 318.7 658.3 325 700 C331.3 741.7 320.8 825.0 330 900 L330 1300 Z"
        context.fill(svg(road, dy: 7), with: .color(Palette.roadCurb))
        let surface = svg(road)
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
            let tent = svg("M169 370 L175 359 L181 370Z")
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
            let tent = svg("M232 598 L250 564 L268 598Z")
            context.fill(tent, with: .color(Palette.gold))
            context.stroke(tent, with: .color(Palette.tentLine), style: StrokeStyle(lineWidth: 2 * s, lineJoin: .round))
            var flagPole = SwiftUI.Path(); flagPole.move(to: pt(250, 564)); flagPole.addLine(to: pt(250, 546))
            context.stroke(flagPole, with: .color(Palette.goldText), style: StrokeStyle(lineWidth: 2 * s, lineCap: .round))
            context.fill(svg("M250 546 L261 550 L250 554Z"), with: .color(Palette.ember))
        }
    }
}

private struct JourneyMap: View {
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
                            .opacity(t == 0 || t >= 1 ? 0 : 1 - t * t)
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
    let onAllSteps: () -> Void
    @Environment(\.dismiss) private var dismiss
    @State private var camp = 1

    private let tips: [(String, String)] = [
        (String(localized: "Small counts"), String(localized: "A nod or a glance is a real step. You don't have to talk to finish one.")),
        (String(localized: "Pick the moment"), String(localized: "Choose a setting that feels safe and ordinary, like a shop or a queue.")),
        (String(localized: "Notice, don't judge"), String(localized: "Afterwards, note one thing you noticed, not how well you did.")),
    ]

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: Metrics.medium + 2) {
                ScrollView(.horizontal) {
                    HStack(spacing: Metrics.small) {
                        ForEach(1...8, id: \.self) { number in
                            let reached = progress.completedCount >= number * 7
                            Button { camp = number } label: {
                                HStack(spacing: 4) {
                                    if reached { Image(systemName: "checkmark").font(.caption2.weight(.black)) }
                                    Text("Camp \(number)")
                                }
                                .typography(.label)
                                .padding(.horizontal, Metrics.medium).frame(minHeight: 36)
                                .foregroundStyle(camp == number ? Palette.onAction : Palette.ink)
                                .background(camp == number ? Palette.action(for: path) : Palette.cardMuted, in: Capsule())
                            }
                            .buttonStyle(PressableButtonStyle())
                            .accessibilityAddTraits(camp == number ? .isSelected : [])
                        }
                    }
                }
                .scrollIndicators(.hidden)
                HStack(spacing: Metrics.medium) {
                    IconTile(kind: .tent, path: path)
                    VStack(alignment: .leading, spacing: 0) {
                        Text(status).typography(.caption).textCase(.uppercase).foregroundStyle(Palette.inkSecondary)
                        Text(names[safe: camp - 1] ?? "").typography(.title)
                    }
                }
                .accessibilityElement(children: .combine)
                VStack(spacing: 0) {
                    ForEach(camp * 7 - 6...camp * 7, id: \.self) { number in
                        stepRow(number)
                        if number < camp * 7 { Divider().padding(.leading, 44) }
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
        .onAppear { camp = initial }
    }

    private var status: String {
        let first = camp * 7 - 6, last = camp * 7
        if progress.completedCount >= last { return String(localized: "Camp \(camp) · Reached") }
        if progress.completedCount >= first - 1 { return String(localized: "Camp \(camp) · Steps \(first)–\(last) · Now") }
        return String(localized: "Camp \(camp) · Steps \(first)–\(last) · Preview")
    }

    private func stepRow(_ number: Int) -> some View {
        let done = number <= progress.completedCount
        let current = number == progress.completedCount + 1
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
            if current { Text("Today").typography(.caption).foregroundStyle(Palette.goldText) }
        }
        .frame(minHeight: 50)
        .accessibilityElement(children: .combine)
        .accessibilityValue(done ? "Done" : current ? "Today" : "Coming up")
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
