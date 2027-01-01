import SwiftUI

/// First launch with an event: when, what worries you, the climb, and a first win.
/// One question or one action per screen (DESIGN.md 24, boards 79–86 and 219–227).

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
    /// For a long list, so the last answer is in view without scrolling.
    var closer = false
    /// A question that waits for its Continue button. Nil when the answers move on by themselves.
    var next: Next?
    let question: () -> AnyView
    @ViewBuilder let answers: Answers
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @AccessibilityFocusState private var questionFocused: Bool
    @State private var questionHeight: CGFloat = 0
    @State private var answersHeight: CGFloat = 0
    struct Next {
        /// An answer is picked. Until then the button is there, but grey.
        let ready: Bool
        let action: () -> Void
    }

    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: Space.beside) {
                if let onBack {
                    BackButton(action: onBack)
                }
                SegmentBar(done: done, current: done, path: path, total: total)
            }
            .padding(.horizontal, Inset.page)
            GeometryReader { geometry in
                ScrollView {
                    page(pip: pip(in: geometry.size.height), snug: isSnug(in: geometry.size.height))
                        .frame(minHeight: geometry.size.height)
                }
                .scrollBounceBehavior(.basedOnSize)
            }
            if let next {
                PrimaryButton(title: String(localized: "Continue"), path: path, action: next.action)
                    .disabled(!next.ready)
                    .padding(.horizontal, Inset.page)
                    .padding(.bottom, Space.tight)
            }
        }
        .onAppear { questionFocused = true }
    }

    private var gap: CGFloat { closer ? Space.beside : Space.section }
    /// Continue stands further from the last answer than the answers do from each other.
    private var foot: CGFloat { next == nil || closer ? Space.close : Space.peer }

    /// On a short screen Pip gives way first, so the answers stay in view. Beside a Continue button,
    /// which never scrolls, he shrinks until every answer fits, and leaves if that isn't enough.
    private func pip(in height: CGFloat) -> CGFloat? {
        guard next != nil else { return min(pipSize, max(PipSize.medium, height * 0.28)) }
        let room = height - questionHeight - answersHeight - 4 * gap - Space.close - foot
        return [pipSize, PipSize.medium, PipSize.small].first { $0 <= min(pipSize, room) }
    }

    /// A 4.7-inch iPhone with a long list beside Continue: rows and gaps tighten, so the quiet way
    /// out isn't hidden behind the button. From the page's height alone, never from what's on it.
    private func isSnug(in height: CGFloat) -> Bool {
        closer && next != nil && height < 580 && !dynamicTypeSize.isAccessibilitySize
    }

    private func page(pip: CGFloat?, snug: Bool) -> some View {
        VStack(spacing: snug ? Space.close : gap) {
            Spacer(minLength: 0)
            if let mood, let pip {
                PipView(size: pip, mood: mood)
            }
            question()
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: .infinity)
                .accessibilityFocused($questionFocused)
                .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { questionHeight = $0 }
            Spacer(minLength: 0)
            VStack(spacing: snug ? Space.close : Space.beside) { answers }
                .controlSize(snug ? .small : .regular)
                .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { answersHeight = $0 }
        }
        .padding(.horizontal, Inset.page)
        .padding(.top, Space.close)
        .padding(.bottom, foot)
    }
}

/// A short list of answers. Tapping one shows it chosen for a moment, then moves on.
/// With `moves` off it only shows the choice, and the page's Continue button goes on.
struct AnswerList<Value: Hashable>: View {
    let options: [(value: Value, title: String)]
    /// A second, quieter line under an answer.
    var details: [Value: String] = [:]
    var selected: Value?
    /// An earlier answer, named beside its row: "Your guess".
    var marked: Value?
    let path: Path
    /// "answer.0", "answer.1"… where the words themselves can change.
    var identifier: String?
    var moves = true
    let onChoose: (Value) -> Void
    @State private var tapped: Value?

    var body: some View {
        ForEach(options.indices, id: \.self) { index in
            let option = options[index]
            ChoiceRow(title: option.title, selected: (tapped ?? selected) == option.value, path: path,
                      note: marked == option.value ? String(localized: "Your guess") : nil, detail: details[option.value]) {
                guard moves else { onChoose(option.value); return }
                guard tapped == nil else { return }
                tapped = option.value
            }
            .accessibilityIdentifier(identifier.map { "\($0).\(index)" } ?? "")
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
}

struct QuietButton: View {
    let title: LocalizedStringKey
    let action: () -> Void
    var body: some View {
        // The room around the words is part of the button, so a tap beside them counts too.
        Button(action: action) {
            Text(title)
                .typography(.button)
                .foregroundStyle(Palette.inkSecondary)
                .frame(maxWidth: .infinity, minHeight: Metrics.minTapTarget)
                .contentShape(Rectangle())
        }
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

    private enum Page { case when, worry, plan, guess, say, proof }
    @State private var page: Page
    @State private var eventDay: Int?
    @State private var worry: EventWorry?
    @State private var guess: Nerves?
    @State private var line: String?
    @State private var editingLine = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    init(model: AppModel, situation: PracticeSituation, path: Path, exerciseSeed: UInt64?, onBack: @escaping () -> Void) {
        self.model = model
        self.situation = situation
        self.path = path
        self.exerciseSeed = exerciseSeed
        self.onBack = onBack
        // Their date and line are kept; the worry is asked again, since it isn't.
        let kept = model.place.setup
        _line = State(initialValue: kept?.line.flatMap { EventPlan.acceptsLine($0) ? $0 : nil })
        switch kept?.day {
        case .on(let day) where day >= Self.today:
            _eventDay = State(initialValue: day)
            _page = State(initialValue: .worry)
        case .unsure: _page = State(initialValue: .worry)
        case .on, nil: _page = State(initialValue: .when)
        }
    }

    private static var timezoneID: String { TimeZone.current.identifier }
    private static var today: Int { (try? DayPolicy(timezoneID: timezoneID).ordinal(at: .now)) ?? 0 }
    private var timezoneID: String { Self.timezoneID }
    private var today: Int { Self.today }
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
        .sheet(isPresented: $editingLine) {
            OwnLineTray(line: line ?? "", path: path) { own in
                line = own
                model.place.updateSetup { $0.line = own }
            }
        }
    }

    private func move(to next: Page) {
        guard next != page else { return }
        withAnimation(Motion.change(reduceMotion)) { page = next }
    }

    private func choose(_ day: Int?) {
        eventDay = day
        model.place.updateSetup { $0.day = day.map { .on($0) } ?? .unsure }
        move(to: .worry)
    }

    @ViewBuilder private var screen: some View {
        switch page {
        case .when:
            AskPage(done: 1, total: 3, path: path, onBack: onBack, next: .init(ready: eventDay != nil) { choose(eventDay) }) {
                AnyView(title("When is it?"))
            } answers: {
                EventCalendar(today: today, timezoneID: timezoneID, selected: eventDay, path: path) { eventDay = $0 }
                QuietButton(title: "Later, or not sure") { choose(nil) }
            }
        case .worry:
            AskPage(done: 2, total: 3, path: path, onBack: { move(to: .when) }, mood: .nervous,
                    next: .init(ready: worry != nil) { move(to: .plan) }) {
                AnyView(title("What worries you most?"))
            } answers: {
                AnswerList(options: EventWorry.allCases.map { ($0, $0.title(for: situation)) }, selected: worry, path: path, moves: false) { worry = $0 }
                QuietButton(title: "Skip") { worry = nil; move(to: .plan) }
            }
        case .plan:
            if let plan, let curriculum = model.curriculum {
                ClimbReadyView(progress: PathProgress(path: path), path: path, facts: plan.facts(today: today, curriculum: curriculum), mood: .determined,
                               onBack: { move(to: .worry) }, action: String(localized: "Take the first step"), onAction: { move(to: .guess) }, onLater: saveForLater)
            } else {
                AskPage(done: 2, total: 3, path: path, onBack: { move(to: .worry) }) {
                    AnyView(title("Your climb could not be made"))
                } answers: {
                    PrimaryButton(title: String(localized: "Try again"), path: path) { line = nil; move(to: .worry) }
                }
            }
        case .guess:
            AskPage(done: 0, total: 3, path: path, onBack: { move(to: .plan) }, mood: nil,
                    next: .init(ready: guess != nil) { move(to: .say) }) {
                AnyView(VStack(spacing: Space.section) {
                    VStack(spacing: Space.beside) {
                        Text("You're about to say this out loud, just you and Pip.")
                            .typography(.body).foregroundStyle(Palette.inkSecondary)
                        Text("\u{201C}\(openingLine)\u{201D}").typography(.title)
                    }
                    Text("How nervous are you?").typography(.display).accessibilityAddTraits(.isHeader)
                })
            } answers: {
                AnswerList(options: Nerves.answers, selected: guess, path: path, moves: false) { guess = $0 }
                QuietButton(title: "Skip") { guess = nil; move(to: .say) }
            }
        case .say:
            AskPage(done: 1, total: 3, path: path, onBack: { move(to: .guess) }, mood: .speaking, pipSize: PipSize.hero) {
                AnyView(VStack(spacing: Space.beside) {
                    Text("Say it out loud, once").typography(.label).foregroundStyle(Palette.accent(for: path))
                    Text("\u{201C}\(openingLine)\u{201D}").typography(.display).accessibilityAddTraits(.isHeader)
                    Text("Whisper it or sign it if you like. Nothing is recorded.")
                        .typography(.label).foregroundStyle(Palette.inkSecondary)
                })
            } answers: {
                PrimaryButton(title: String(localized: "I said it"), path: path) { move(to: .proof) }
                QuietButton(title: "Use another line") { editingLine = true }
            }
        case .proof:
            if let plan, let step = model.curriculum?.eventStep(plan, at: 1) {
                FinishStepFlow(model: model, subject: .step(step), path: path, completedBefore: 0, guess: guess, sparksBefore: 0, isFirst: true,
                               setup: .init(did: did, lightsAtOnce: true, onBack: { move(to: .say) }) { felt in
                                   await model.finishEventSetup(plan: plan, exerciseSeed: exerciseSeed, firstStep: (guess, felt))
                               }, onFinished: model.enterClimb)
            }
        }
    }

    private var did: String {
        switch situation {
        case .presentation: String(localized: "You've said your first line for your presentation.")
        case .interview: String(localized: "You've said your first line for your interview.")
        case .group: String(localized: "You've said your first line for your meeting.")
        case .boundary: String(localized: "You've said your first line for your conversation.")
        case .conversation: String(localized: "You've said your first line for meeting people.")
        case .call: String(localized: "You've said your first line for your call.")
        }
    }

    private func title(_ text: LocalizedStringKey) -> some View {
        Text(text).typography(.display).accessibilityAddTraits(.isHeader)
    }

    /// "Start later" goes straight to the trail.
    private func saveForLater() {
        guard let plan else { return }
        Task {
            guard await model.finishEventSetup(plan: plan, exerciseSeed: exerciseSeed, firstStep: nil) else { return }
            model.enterClimb()
        }
    }
}

// MARK: - When

/// Two full weeks ahead, or whole `weeks`. A tap picks the day; the page's button goes on. At large text sizes the days become a list.
struct EventCalendar: View {
    let today: Int
    let timezoneID: String
    let selected: Int?
    let path: Path
    /// Nil reaches `EventDays.reach` days ahead; the days after that are grey.
    var weeks: Int?
    /// The date it had before, outlined.
    var was: Int?
    /// A question's calendar has a card of its own; the sheet already is one.
    var framed = true
    let onChoose: (Int) -> Void
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    private var calendar: Calendar {
        var calendar = Calendar.current
        calendar.timeZone = TimeZone(identifier: timezoneID) ?? .current
        return calendar
    }
    private func date(_ day: Int) -> Date { (try? DayPolicy(timezoneID: timezoneID).date(for: day)) ?? .now }
    private var days: EventDays {
        EventDays(today: today, weekday: (calendar.component(.weekday, from: date(today)) - calendar.firstWeekday + 7) % 7, weeks: weeks)
    }
    private func spoken(_ day: Int) -> String {
        let name = date(day).formatted(.dateTime.weekday(.wide).day().month(.wide))
        return day == today ? String(localized: "Today, \(name)") : name
    }
    private func isOn(_ day: Int) -> Bool { selected == day }

    var body: some View {
        Group {
            if dynamicTypeSize.isAccessibilitySize {
                VStack(spacing: Space.beside) {
                    ForEach(days.offered, id: \.self) { day in
                        ChoiceRow(title: spoken(day), selected: isOn(day), path: path) { onChoose(day) }
                    }
                }
            } else if framed {
                grid.padding(.horizontal, Inset.row).padding(.vertical, Inset.card).cardSurface()
            } else {
                grid
            }
        }
        .haptic(.choose, trigger: selected) { _, new in new != nil }
        .sound(.choose, trigger: selected) { _, new in new != nil }
    }

    private var grid: some View {
        let days = days
        return LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: Space.tight), count: 7), spacing: Space.close) {
            ForEach(0..<7, id: \.self) { index in
                Text(calendar.veryShortStandaloneWeekdaySymbols[(calendar.firstWeekday - 1 + index) % 7])
                    .typography(.caption).foregroundStyle(Palette.inkSecondary)
                    .accessibilityHidden(true)
            }
            ForEach(days.shown, id: \.self) { day in
                if !days.offered.contains(day) {
                    number(day).foregroundStyle(Palette.disabledMark).accessibilityHidden(true)
                } else {
                    Button { onChoose(day) } label: {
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
