import SwiftUI

/// First launch with an event: when, what worries you, the climb, and a first win.
/// One question or one action per screen (DESIGN.md 24, boards 79–86 and 91).

// MARK: - Shared pieces

/// Pip and one question up top, the answers in reach of the thumb. It scrolls when the text is large.
struct AskPage<Answers: View>: View {
    let done: Int
    let total: Int
    let path: Path
    /// Nil once there's nothing to go back to.
    var onBack: (() -> Void)?
    var mood: PipView.Mood? = .encouraging
    var pipSize = PipSize.large
    let question: () -> AnyView
    @ViewBuilder let answers: Answers
    @AccessibilityFocusState private var questionFocused: Bool

    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: Space.beside) {
                if let onBack {
                    Button(action: onBack) {
                        Image(systemName: "chevron.left")
                            .font(.body.weight(.bold))
                            .frame(width: Metrics.minTapTarget, height: Metrics.minTapTarget)
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .padding(.leading, -Space.beside)
                    .accessibilityLabel("Back")
                }
                SegmentBar(done: done, current: done, path: path, total: total)
            }
            .padding(.horizontal, Inset.page)
            GeometryReader { geometry in
                ScrollView {
                    VStack(spacing: Space.section) {
                        Spacer(minLength: 0)
                        if let mood {
                            // On a short screen Pip gives way first, so the answers stay in view.
                            PipView(size: min(pipSize, max(PipSize.medium, geometry.size.height * 0.28)), mood: mood)
                        }
                        question()
                            .multilineTextAlignment(.center)
                            .fixedSize(horizontal: false, vertical: true)
                            .frame(maxWidth: .infinity)
                            .accessibilityFocused($questionFocused)
                        Spacer(minLength: 0)
                        VStack(spacing: Space.beside) { answers }
                    }
                    .padding(.horizontal, Inset.page)
                    .padding(.vertical, Space.close)
                    .frame(minHeight: geometry.size.height)
                }
                .scrollBounceBehavior(.basedOnSize)
            }
        }
        .onAppear { questionFocused = true }
    }
}

/// A short list of answers. Tapping one shows it chosen for a moment, then moves on.
struct AnswerList<Value: Hashable>: View {
    let options: [(value: Value, title: String)]
    var selected: Value?
    /// An earlier answer, named beside its row: "Your guess".
    var marked: Value?
    let path: Path
    let onChoose: (Value) -> Void
    @State private var tapped: Value?

    var body: some View {
        ForEach(options, id: \.value) { option in
            ChoiceRow(title: option.title, selected: (tapped ?? selected) == option.value, path: path,
                      note: marked == option.value ? String(localized: "Your guess") : nil) {
                guard tapped == nil else { return }
                tapped = option.value
            }
        }
        .haptic(.choose, trigger: tapped) { _, new in new != nil }
        .sound(.choose, trigger: tapped) { _, new in new != nil }
        .task(id: tapped) {
            guard let tapped else { return }
            do { try await Task.sleep(for: .seconds(Motion.answerPause)) } catch { return }
            onChoose(tapped)
            self.tapped = nil
        }
    }
}

struct QuietButton: View {
    let title: LocalizedStringKey
    let action: () -> Void
    var body: some View {
        Button(title, action: action)
            .typography(.button)
            .foregroundStyle(Palette.inkSecondary)
            .frame(maxWidth: .infinity, minHeight: Metrics.minTapTarget)
            .contentShape(Rectangle())
    }
}

/// The words for a step, wherever the step is shown.
struct SayCard: View {
    var title: LocalizedStringKey = "Say"
    let text: String
    var body: some View {
        VStack(alignment: .leading, spacing: Space.tight) {
            Text(title).typography(.caption).textCase(.uppercase).tracking(0.5).foregroundStyle(Palette.goldText)
            Text("\u{201C}\(text)\u{201D}").typography(.cardTitle).foregroundStyle(Palette.ink)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(Inset.row)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Palette.goldTint, in: RoundedRectangle(cornerRadius: Metrics.chipCardRadius))
        .accessibilityElement(children: .combine)
    }
}

extension EventWorry {
    func title(for situation: PracticeSituation) -> String {
        switch (self, situation) {
        case (.questions, .conversation): return String(localized: "Awkward questions")
        case (.questions, .boundary): return String(localized: "Being pushed for an answer")
        case (.judged, .boundary): return String(localized: "Their reaction")
        case (.questions, .group): return String(localized: "Unexpected follow-ups")
        default: break
        }
        return switch self {
        case .forgetting: String(localized: "Forgetting what to say")
        case .shaking: String(localized: "My voice shaking")
        case .judged: String(localized: "People judging me")
        case .questions: String(localized: "Questions I can't answer")
        }
    }
}

/// What's coming up: the first question (board 79).
enum ComingUp: CaseIterable, Hashable {
    case presentation, interview, meeting, conversation, people
    var title: String {
        switch self {
        case .presentation: String(localized: "A presentation")
        case .interview: String(localized: "A job interview")
        case .meeting: String(localized: "A meeting or group discussion")
        case .conversation: String(localized: "A hard conversation or negotiation")
        case .people: String(localized: "Meeting new people")
        }
    }
    var situation: PracticeSituation {
        switch self {
        case .presentation: .presentation
        case .interview: .interview
        case .meeting: .group
        case .conversation: .boundary
        case .people: .conversation
        }
    }
    var path: Path {
        switch self {
        case .presentation, .interview, .meeting: .speaking
        case .conversation: .assertiveness
        case .people: .social
        }
    }
}

// MARK: - The flow

struct EventSetupView: View {
    let model: AppModel
    let situation: PracticeSituation
    let path: Path
    let exerciseSeed: UInt64?
    let onBack: () -> Void

    private enum Page { case when, worry, making, plan, guess, say, felt, proof }
    @State private var page = Page.when
    @State private var eventDay: Int?
    @State private var worry: EventWorry?
    @State private var guess: Nerves?
    @State private var felt: Nerves?
    @State private var line: String?
    /// Made once: coming back to change an answer goes straight to the new plan.
    @State private var made = false
    @State private var editingLine = false
    @State private var wins = 0
    @State private var invalidPlan = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private var timezoneID: String { TimeZone.current.identifier }
    private var today: Int { (try? DayPolicy(timezoneID: timezoneID).ordinal(at: .now)) ?? 0 }
    private var plan: EventPlan? {
        // Past midnight on this screen, a day that has gone by counts as "not sure".
        let day = eventDay.flatMap { $0 >= today ? $0 : nil }
        return model.curriculum?.eventPlan(situation: situation, worry: worry, eventDay: day, today: today, line: line)
    }
    private var openingLine: String {
        plan.flatMap { model.curriculum?.eventStep($0, at: 1)?.say } ?? ""
    }

    var body: some View {
        ZStack {
            screen.id(page).transition(.opacity)
        }
        .disabled(model.busy)
        .haptic(.finish, trigger: wins)
        .sound(.spark, trigger: wins)
        .sheet(isPresented: $editingLine) {
            OwnLineTray(line: line ?? "", path: path) { line = $0 }
        }
        .alert("Your climb could not be made", isPresented: $invalidPlan) {
            Button("Try again") { line = nil; move(to: .worry) }
        } message: {
            Text("Keep Pip's line or choose another worry.")
        }
    }

    private func move(to next: Page) {
        guard next != page else { return }
        withAnimation(Motion.change(reduceMotion)) { page = next }
    }

    @ViewBuilder private var screen: some View {
        switch page {
        case .when:
            AskPage(done: 1, total: 3, path: path, onBack: onBack) {
                AnyView(title("When is it?"))
            } answers: {
                EventCalendar(today: today, timezoneID: timezoneID, selected: eventDay, path: path) { day in
                    eventDay = day
                    move(to: .worry)
                }
                QuietButton(title: "Later, or not sure") { eventDay = nil; move(to: .worry) }
            }
        case .worry:
            AskPage(done: 2, total: 3, path: path, onBack: { move(to: .when) }, mood: .nervous) {
                AnyView(title("What worries you most?"))
            } answers: {
                AnswerList(options: EventWorry.allCases.map { ($0, $0.title(for: situation)) }, selected: worry, path: path) {
                    worry = $0
                    showPlan()
                }
                QuietButton(title: "Skip") { worry = nil; showPlan() }
            }
        case .making:
            if let plan, let curriculum = model.curriculum {
                MakingClimbView(path: path, lines: MakingLine.lines(for: plan, today: today, curriculum: curriculum)) {
                    made = true
                    move(to: .plan)
                }
            }
        case .plan:
            if let plan {
                EventPlanView(plan: plan, today: today, timezoneID: timezoneID, onBack: { move(to: .worry) },
                              onStart: { move(to: .guess) }, onLater: { save(nil) })
            } else {
                AskPage(done: 2, total: 3, path: path, onBack: { move(to: .worry) }) {
                    AnyView(title("Your climb could not be made"))
                } answers: {
                    PrimaryButton(title: String(localized: "Try again"), path: path) { line = nil; move(to: .worry) }
                }
            }
        case .guess:
            AskPage(done: 0, total: 4, path: path, onBack: { move(to: .plan) }, mood: nil) {
                AnyView(VStack(spacing: Space.section) {
                    VStack(spacing: Space.beside) {
                        Text("You're about to say this out loud, just you and Pip.")
                            .typography(.body).foregroundStyle(Palette.inkSecondary)
                        Text("\u{201C}\(openingLine)\u{201D}").typography(.title)
                    }
                    Text("How nervous are you?").typography(.display).accessibilityAddTraits(.isHeader)
                })
            } answers: {
                nerves(guess) { guess = $0; move(to: .say) }
                QuietButton(title: "Skip") { guess = nil; move(to: .say) }
            }
        case .say:
            AskPage(done: 1, total: 4, path: path, onBack: { move(to: .guess) }, mood: .speaking, pipSize: PipSize.hero) {
                AnyView(VStack(spacing: Space.beside) {
                    Text("Say it out loud, once").typography(.label).foregroundStyle(Palette.accent(for: path))
                    Text("\u{201C}\(openingLine)\u{201D}").typography(.display).accessibilityAddTraits(.isHeader)
                    Text("Whisper it or sign it if you like. Nothing is recorded.")
                        .typography(.label).foregroundStyle(Palette.inkSecondary)
                })
            } answers: {
                PrimaryButton(title: String(localized: "I said it"), path: path) { move(to: .felt) }
                QuietButton(title: "Use another line") { editingLine = true }
            }
        case .felt:
            AskPage(done: 2, total: 4, path: path, onBack: { move(to: .say) }) {
                AnyView(title("How did it feel?"))
            } answers: {
                nerves(felt) { value in
                    felt = value
                    save((guess, value))
                }
                QuietButton(title: "Skip") { felt = nil; save((guess, nil)) }
            }
        case .proof:
            // Already saved: nothing to go back to. Ratings are optional.
            AskPage(done: 4, total: 4, path: path, mood: proofMood, pipSize: PipSize.hero) {
                if let guess, let felt { return AnyView(proof(guess, felt)) }
                return AnyView(title("You did it."))
            } answers: {
                PrimaryButton(title: String(localized: "Continue"), path: path) { model.enterClimb() }
            }
        }
    }

    private var proofMood: PipView.Mood {
        if let guess, let felt, felt > guess { return .relieved }
        return .celebrating
    }

    private func showPlan() { move(to: made || plan == nil ? .plan : .making) }

    private func title(_ text: LocalizedStringKey) -> some View {
        Text(text).typography(.display).accessibilityAddTraits(.isHeader)
    }

    private func nerves(_ selected: Nerves?, _ choose: @escaping (Nerves) -> Void) -> some View {
        AnswerList(options: [(.calm, String(localized: "Calm")), (.little, String(localized: "A little")),
                             (.quite, String(localized: "Quite")), (.very, String(localized: "Very"))],
                   selected: selected, path: path, onChoose: choose)
    }

    private func proof(_ guess: Nerves, _ felt: Nerves) -> some View {
        VStack(spacing: Space.peer) {
            title(felt < guess ? "Easier than you guessed."
                  : felt > guess ? "Harder than you guessed. You still did it." : "Just as you guessed. And you did it.")
            ViewThatFits(in: .horizontal) {
                HStack(spacing: Space.peer) {
                    compared("You guessed", guess, Palette.ink)
                    Image(systemName: "arrow.right").font(.body.weight(.bold)).foregroundStyle(Palette.disabledMark)
                        .accessibilityHidden(true)
                    compared("It felt", felt, Palette.accent(for: path))
                }
                VStack(spacing: Space.beside) {
                    compared("You guessed", guess, Palette.ink)
                    compared("It felt", felt, Palette.accent(for: path))
                }
            }
        }
    }

    private func compared(_ label: LocalizedStringKey, _ value: Nerves, _ color: Color) -> some View {
        VStack(spacing: Space.tight) {
            Text(label).typography(.label).foregroundStyle(Palette.inkSecondary)
            Text(value.short).typography(.title).foregroundStyle(color)
        }
        .accessibilityElement(children: .combine)
    }

    /// With a first step it stays here for the win; "Start later" goes straight to the trail.
    private func save(_ first: (expected: Nerves?, felt: Nerves?)?) {
        guard let plan else { invalidPlan = true; return }
        Task {
            guard await model.finishEventSetup(plan: plan, exerciseSeed: exerciseSeed, firstStep: first) else { return }
            if first == nil { model.enterClimb() } else { move(to: .proof); wins += 1 }
        }
    }
}

// MARK: - When

/// This week and the next ones, one tap on the day. At large text sizes the days become a list.
struct EventCalendar: View {
    let today: Int
    let timezoneID: String
    let selected: Int?
    let path: Path
    var weeks = 2
    /// The date it had before, outlined.
    var was: Int?
    /// Setup shows the answer for a moment and moves on; the sheet waits for its button.
    var moves = true
    let onChoose: (Int) -> Void
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @State private var tapped: Int?

    private var calendar: Calendar {
        var calendar = Calendar.current
        calendar.timeZone = TimeZone(identifier: timezoneID) ?? .current
        return calendar
    }
    private func date(_ day: Int) -> Date { (try? DayPolicy(timezoneID: timezoneID).date(for: day)) ?? .now }
    private var firstDay: Int {
        today - (calendar.component(.weekday, from: date(today)) - calendar.firstWeekday + 7) % 7
    }
    private func spoken(_ day: Int) -> String {
        let name = date(day).formatted(.dateTime.weekday(.wide).day().month(.wide))
        return day == today ? String(localized: "Today, \(name)") : name
    }
    private func isOn(_ day: Int) -> Bool { (tapped ?? selected) == day }

    var body: some View {
        Group {
            if dynamicTypeSize.isAccessibilitySize {
                VStack(spacing: Space.beside) {
                    ForEach(today..<(firstDay + weeks * 7), id: \.self) { day in
                        ChoiceRow(title: spoken(day), selected: isOn(day), path: path) { tap(day) }
                    }
                }
            } else if !moves {
                grid
            } else {
                grid.padding(.horizontal, Inset.row).padding(.vertical, Inset.card).cardSurface()
            }
        }
        .haptic(.choose, trigger: moves ? tapped : selected) { _, new in new != nil }
        .sound(.choose, trigger: moves ? tapped : selected) { _, new in new != nil }
        .task(id: tapped) {
            guard let tapped else { return }
            do { try await Task.sleep(for: .seconds(Motion.answerPause)) } catch { return }
            onChoose(tapped)
            self.tapped = nil
        }
    }

    private func tap(_ day: Int) {
        guard moves else { onChoose(day); return }
        guard tapped == nil else { return }
        tapped = day
    }

    private var grid: some View {
        LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: Space.tight), count: 7), spacing: Space.close) {
            ForEach(0..<7, id: \.self) { index in
                Text(calendar.veryShortStandaloneWeekdaySymbols[(calendar.firstWeekday - 1 + index) % 7])
                    .typography(.caption).foregroundStyle(Palette.inkSecondary)
                    .accessibilityHidden(true)
            }
            ForEach(firstDay..<(firstDay + weeks * 7), id: \.self) { day in
                if day < today {
                    number(day).foregroundStyle(Palette.disabledMark).accessibilityHidden(true)
                } else {
                    Button { tap(day) } label: {
                        number(day)
                            .foregroundStyle(isOn(day) ? Palette.onAction : Palette.ink)
                            .background(isOn(day) ? Palette.action(for: path) : .clear,
                                        in: RoundedRectangle(cornerRadius: Metrics.chipCardRadius))
                            .overlay {
                                if day == (was ?? today) && !isOn(day) {
                                    RoundedRectangle(cornerRadius: Metrics.chipCardRadius)
                                        .strokeBorder(was == nil ? Palette.hairline : Palette.accent(for: path), lineWidth: Stroke.selected)
                                }
                            }
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(PressableButtonStyle())
                    .accessibilityLabel(spoken(day))
                    .accessibilityAddTraits(isOn(day) ? .isSelected : [])
                    .accessibilityIdentifier("event.day.\(day - today)")
                }
            }
        }
    }

    private func number(_ day: Int) -> some View {
        Text(calendar.component(.day, from: date(day)), format: .number.grouping(.never))
            .typography(.cardTitle)
            .frame(maxWidth: .infinity, minHeight: 48)
    }
}

// MARK: - The climb at a glance

private struct EventPlanView: View {
    let plan: EventPlan
    let today: Int
    let timezoneID: String
    let onBack: () -> Void
    let onStart: () -> Void
    let onLater: () -> Void
    @State private var panelTop: CGFloat = .infinity
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    private var count: Int { plan.challengeIDs.count }
    private var heading: LocalizedStringKey {
        switch plan.situation {
        case .presentation: count == 1 ? "One step before your presentation" : "\(count) small steps to your presentation"
        case .interview: count == 1 ? "One step before your interview" : "\(count) small steps to your interview"
        case .conversation: count == 1 ? "One step before meeting people" : "\(count) small steps to meeting people"
        case .group: count == 1 ? "One step before your meeting" : "\(count) small steps to your meeting"
        case .boundary: count == 1 ? "One step before your conversation" : "\(count) small steps to your conversation"
        case .call: count == 1 ? "One step before your call" : "\(count) small steps to your call"
        }
    }
    private var pace: LocalizedStringKey {
        switch count {
        case 1: "Two minutes. It's free."
        case ...7: "One a day. They're all free."
        default: "One a day. The first 7 are free."
        }
    }
    private var when: String? {
        guard let day = plan.eventDay else { return nil }
        if day == today { return String(localized: "Today") }
        if day == today + 1 { return String(localized: "Tomorrow") }
        return (try? DayPolicy(timezoneID: timezoneID).date(for: day))?.formatted(.dateTime.day().month(.wide))
    }

    var body: some View {
        if dynamicTypeSize.isAccessibilitySize { largeText } else { trail }
    }

    /// Very large text gets one scrolling page, like the questions before it, instead of the trail.
    private var largeText: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: Space.peer) {
                back
                PipView(size: PipSize.large, mood: .nervous).frame(maxWidth: .infinity)
                Text(heading).typography(.title).accessibilityAddTraits(.isHeader)
                if let when { Label(when, systemImage: "flag.fill").typography(.label) }
                Text(pace).typography(.label).foregroundStyle(Palette.inkSecondary)
                PrimaryButton(title: String(localized: "Take the first step"), path: plan.path, action: onStart)
                QuietButton(title: "Start later", action: onLater)
            }
            .fixedSize(horizontal: false, vertical: true)
            .padding(.horizontal, Inset.page)
        }
    }

    private var back: some View {
        Button(action: onBack) {
            Image(systemName: "chevron.left")
                .font(.body.weight(.bold))
                .frame(width: Metrics.minTapTarget, height: Metrics.minTapTarget)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .padding(.leading, -Space.beside)
        .accessibilityLabel("Back")
    }

    private var trail: some View {
        ZStack(alignment: .top) {
            TrailScene(progress: PathProgress(path: plan.path), path: plan.path, floor: panelTop, pipMood: .nervous)
                .ignoresSafeArea()
                // Drawn stops, chips and Pip are one picture, named as on the Climb.
                .accessibilityElement(children: .ignore)
                .accessibilityLabel("Trail, with Pip at the start")
                .accessibilityIdentifier("trailScene")
            VStack(spacing: 0) {
                ScrollView {
                    VStack(alignment: .leading, spacing: Space.close) {
                        // Beside the arrow, so two lines end above the summit's flag.
                        HStack(alignment: .firstTextBaseline, spacing: 0) {
                            back
                            Text(heading).typography(.display).accessibilityAddTraits(.isHeader)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                        if let when {
                            Label(when, systemImage: "flag.fill").typography(.label)
                                .padding(.horizontal, Inset.chip).padding(.vertical, Space.close)
                                .background(Palette.card, in: RoundedRectangle(cornerRadius: Metrics.iconTileRadius))
                                .elevation(.raised)
                        }
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.horizontal, Inset.page)
                }
                .scrollBounceBehavior(.basedOnSize)
                VStack(spacing: Space.beside) {
                    Text(pace).typography(.label).multilineTextAlignment(.center)
                    PrimaryButton(title: String(localized: "Take the first step"), path: plan.path, action: onStart)
                    QuietButton(title: "Start later", action: onLater)
                }
                .padding(.horizontal, Inset.card).padding(.top, Inset.card).padding(.bottom, Space.close)
                .frame(maxWidth: .infinity)
                .cardSurface(.raised)
                .padding(.horizontal, Inset.page)
                .padding(.bottom, Space.close)
                .onGeometryChange(for: CGFloat.self) { $0.frame(in: .global).minY } action: { panelTop = $0 }
            }
        }
    }
}

// MARK: - Another line

/// Their own first sentence, only for those who ask to write it.
struct OwnLineTray: View {
    @State var line: String
    let path: Path
    let onUse: (String?) -> Void
    @Environment(\.dismiss) private var dismiss
    @FocusState private var focused: Bool
    private var clean: String { line.trimmingCharacters(in: .whitespacesAndNewlines) }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: Space.beside) {
                Text("Your first sentence").typography(.title).accessibilityAddTraits(.isHeader)
                TextField("Good morning, I'm…", text: $line, axis: .vertical)
                    .typography(.body)
                    .lineLimit(2...4)
                    .focused($focused)
                    .submitLabel(.done)
                    .onChange(of: line) { _, new in
                        if new.hasSuffix("\n") { line = String(new.dropLast()); focused = false }
                        // Do not silently truncate pasted text or split a complex character.
                    }
                    .padding(Inset.row)
                    .background(Palette.card, in: RoundedRectangle(cornerRadius: Metrics.optionRadius))
                    .overlay(RoundedRectangle(cornerRadius: Metrics.optionRadius).strokeBorder(Palette.hairline, lineWidth: Stroke.hairline))
                    .accessibilityLabel("Your first sentence")
                if !clean.isEmpty && !EventPlan.acceptsLine(clean) {
                    Text("Make your line a little shorter.").typography(.label).foregroundStyle(Palette.inkSecondary)
                }
                PrimaryButton(title: String(localized: "Use this line"), path: path) {
                    guard EventPlan.acceptsLine(clean) else { return }
                    onUse(clean); dismiss()
                }
                .disabled(!EventPlan.acceptsLine(clean))
                .opacity(EventPlan.acceptsLine(clean) ? 1 : 0.5)
                QuietButton(title: "Keep Pip's line") { onUse(nil); dismiss() }
            }
            .padding(.horizontal, Inset.page)
            .padding(.top, Space.section)
        }
        .scrollBounceBehavior(.basedOnSize)
        .foregroundStyle(Palette.ink)
        .background(Palette.ground.ignoresSafeArea())
        .floatingSheetStyle()
        .presentationDetents([.medium, .large])
        .presentationDragIndicator(.visible)
        .onAppear { focused = true }
    }
}
