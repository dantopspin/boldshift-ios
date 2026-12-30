import SwiftUI

/// Counting down to a real event on the Climb, moving its date, the day itself and the day
/// after (DESIGN.md 29, boards 145–149). The rules live in the core: `EventClimb.swift`.

extension EventPhase {
    /// The Climb's title and the quiet line under it, until it's over.
    func heading(for situation: PracticeSituation) -> (title: LocalizedStringKey, line: String) {
        let event: (title: LocalizedStringKey, spoken: String) = switch situation {
        case .presentation: ("Your presentation", String(localized: "Your presentation"))
        case .interview: ("Your interview", String(localized: "Your interview"))
        case .conversation: ("Meeting new people", String(localized: "Meeting new people"))
        case .group: ("Your meeting", String(localized: "Your meeting"))
        case .boundary: ("Your conversation", String(localized: "Your conversation"))
        case .call: ("Your call", String(localized: "Your call"))
        }
        return switch self {
        case .unscheduled: (event.title, String(localized: "Add a date"))
        case .counting(let days): (event.title, Self.daysToGo(days))
        case .today: ("Today's the day", event.spoken)
        case .after: (event.title, String(localized: "How did it go?"))
        }
    }
    static func daysToGo(_ days: Int) -> String {
        switch days {
        case ...0: String(localized: "It's today")
        case 1: String(localized: "It's tomorrow")
        default: String(localized: "\(days) days to go")
        }
    }
}

// MARK: - The sheet

/// One small page at a time: the days left, a new date, taking it off, or how it went.
struct EventSheet: View {
    enum Page: Hashable { case days, move, remove, after, thanks(EventOutcome) }

    let model: AppModel
    let profile: Profile
    let today: Int
    @State var page: Page
    /// The content's height, so the sheet fits it.
    let onHeight: (CGFloat) -> Void
    @State private var chosen: Int?
    @Environment(\.dismiss) private var dismiss
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    private var event: EventPlan? { profile.event }
    private var path: Path { event?.path ?? profile.selectedPath }
    /// Its steps are past the free ones: the days and the opening line are what's left.
    private var locked: Bool {
        profile.eventStepsLeft > 0 && profile.progress(for: path).completedCount >= 7 && model.purchases.checked && !model.purchases.hasPro
    }
    private var days: Int? { event?.eventDay.map { $0 - today } }

    var body: some View {
        ScrollView {
            content
                .id(page)
                .transition(.opacity)
                .fixedSize(horizontal: false, vertical: true)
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
        .disabled(model.busy)
    }

    private func move(to next: Page) { withAnimation(Motion.change(reduceMotion)) { page = next } }

    @ViewBuilder private var content: some View {
        switch page {
        case .days: daysPage
        case .move: movePage
        case .remove: removePage
        case .after: afterPage
        case .thanks(let outcome): thanksPage(outcome)
        }
    }

    // MARK: Days left (board 146)

    private var daysPage: some View {
        VStack(spacing: Space.peer) {
            VStack(spacing: Space.tight) {
                title(event?.eventDay.map { date($0, .wide) } ?? String(localized: "No date yet"))
                if let days {
                    Text(EventPhase.daysToGo(days)).typography(.body).foregroundStyle(Palette.inkSecondary)
                }
            }
            if let days, days > 0, !dynamicTypeSize.isAccessibilitySize {
                DayStones(today: today, days: days, path: path) { weekday($0) }
            }
            Text(pace).typography(.body).foregroundStyle(Palette.inkSecondary).multilineTextAlignment(.center)
            VStack(spacing: Space.close) {
                PrimaryButton(title: days == nil ? String(localized: "Add a date") : String(localized: "Change the date"), path: path) {
                    chosen = event?.eventDay.flatMap { $0 >= today ? $0 : nil }
                    move(to: .move)
                }
                QuietButton(title: "It's not happening") { move(to: .remove) }
            }
        }
    }

    private var pace: LocalizedStringKey {
        guard let event else { return "" }
        if days == 0 {
            return event.situation == .boundary
                ? "Rehearse your opening line privately. You can choose whether to have the conversation."
                : "Say your opening line once before you go in. That's all today asks."
        }
        if locked { return "Its small steps come with Pro. Your opening line on the day is free." }
        if profile.eventStepsLeft == 0 { return "Your steps for it are done. You're ready whenever it comes." }
        guard model.curriculum?.endsWithRunThrough(event) == true else { return "One small step a day until then." }
        return event.situation == .presentation
            ? "One small step a day. The whole talk, start to end, comes last."
            : "One small step a day. A full rehearsal comes last."
    }

    // MARK: A new date (board 147)

    private var movePage: some View {
        VStack(spacing: Space.peer) {
            title(days == nil ? String(localized: "When is it?") : String(localized: "When is it now?"))
            EventCalendar(today: today, timezoneID: profile.timezoneID, selected: chosen, path: path,
                          weeks: 4, was: event?.eventDay, framed: false) { chosen = $0 }
            if let change {
                VStack(spacing: Space.tight) {
                    Text(change.text).typography(.label)
                    if change.reachesPro {
                        Text("The first 7 steps are free.").typography(.label).foregroundStyle(Palette.inkSecondary)
                    }
                }
                .multilineTextAlignment(.center)
                .padding(Inset.row)
                .frame(maxWidth: .infinity)
                .background(Palette.tint(for: path), in: RoundedRectangle(cornerRadius: Metrics.chipCardRadius))
                .accessibilityElement(children: .combine)
            }
            VStack(spacing: Space.close) {
                PrimaryButton(title: saveTitle, path: path) { save(chosen) }
                    .disabled(chosen == nil)
                QuietButton(title: "Not sure yet") { save(nil) }
            }
        }
    }

    private var saveTitle: String {
        guard let chosen else { return String(localized: "Pick a day") }
        if chosen == event?.eventDay { return String(localized: "Keep this date") }
        let day = date(chosen, .abbreviated)
        return event?.eventDay == nil ? String(localized: "Set it to \(day)") : String(localized: "Move it to \(day)")
    }

    /// What the new date does to the steps, said before it's saved.
    private var change: (text: String, reachesPro: Bool)? {
        guard let chosen, chosen != event?.eventDay,
              let moved = model.curriculum?.movedEvent(of: profile, to: chosen, today: today) else { return nil }
        let left = profile.stepsLeft(in: moved)
        let more = left - profile.eventStepsLeft
        let steps = switch more {
        case 1: String(localized: "1 more small step.")
        case 2...: String(localized: "\(more) more small steps.")
        case -1: String(localized: "1 step fewer.")
        case ..<(-1): String(localized: "\(-more) steps fewer.")
        default: String(localized: "Your steps stay the same.")
        }
        if locked { return (EventPhase.daysToGo(chosen - today), false) }
        return ("\(EventPhase.daysToGo(chosen - today)). \(steps)",
                left > 0 && moved.lastStep > 7 && model.purchases.checked && !model.purchases.hasPro)
    }

    private func save(_ day: Int?) {
        guard day == nil || day != event?.eventDay else { dismiss(); return }
        Task { if await model.moveEvent(to: day) { dismiss() } }
    }

    // MARK: Not happening

    private var removePage: some View {
        VStack(spacing: Space.peer) {
            PipView(size: PipSize.medium, mood: .relieved)
            VStack(spacing: Space.close) {
                title(String(localized: "Take it off your climb?"))
                Text("Your finished steps and sparks stay. The everyday climb carries on from here.")
                    .typography(.body).foregroundStyle(Palette.inkSecondary).multilineTextAlignment(.center)
            }
            VStack(spacing: Space.close) {
                PrimaryButton(title: String(localized: "Take it off"), path: path) {
                    Task { if await model.closeEvent(.cancelled) { dismiss() } }
                }
                QuietButton(title: "Keep it") { move(to: .days) }
            }
        }
    }

    // MARK: How it went (board 149)

    private var afterPage: some View {
        VStack(spacing: Space.peer) {
            PipView(size: PipSize.medium, mood: .happy)
            title(String(localized: "How did it go?"))
            VStack(spacing: Space.beside) {
                AnswerList(options: [(EventOutcome.better, String(localized: "Better than I thought")),
                                     (.expected, String(localized: "About what I expected")),
                                     (.harder, String(localized: "Harder than I thought"))], path: path) { outcome in
                    Task { if await model.closeEvent(outcome) { move(to: .thanks(outcome)) } }
                }
                QuietButton(title: "It was moved") { chosen = nil; move(to: .move) }
            }
        }
    }

    private func thanksPage(_ outcome: EventOutcome) -> some View {
        VStack(spacing: Space.peer) {
            TouchPip(size: PipSize.large, mood: outcome == .harder ? .relieved : .celebrating, moment: outcome == .harder ? .calm : .proud)
            VStack(spacing: Space.close) {
                title(String(localized: "You did it."))
                Text(outcome == .better ? "And it was easier than the worry."
                     : outcome == .harder ? "It was hard, and you stood up anyway. That's the brave part."
                     : "You knew what was coming, and you went.")
                    .typography(.body).foregroundStyle(Palette.inkSecondary).multilineTextAlignment(.center)
            }
            PrimaryButton(title: String(localized: "Back to my climb"), path: path) { dismiss() }
        }
    }

    // MARK: Shared

    private func title(_ text: String) -> some View {
        Text(text).typography(.display).multilineTextAlignment(.center).accessibilityAddTraits(.isHeader)
    }
    private func style(_ format: Date.FormatStyle) -> Date.FormatStyle {
        var format = format
        format.timeZone = TimeZone(identifier: profile.timezoneID) ?? .current
        return format
    }
    private func day(_ ordinal: Int) -> Date { (try? DayPolicy(timezoneID: profile.timezoneID).date(for: ordinal)) ?? .now }
    private func date(_ ordinal: Int, _ month: Date.FormatStyle.Symbol.Month) -> String {
        day(ordinal).formatted(style(.dateTime.weekday(.wide).day().month(month)))
    }
    private func weekday(_ ordinal: Int) -> String { day(ordinal).formatted(style(.dateTime.weekday(.abbreviated))) }
}

/// Each day left is a stone and the flag is the day itself. Longer waits leave out the middle.
private struct DayStones: View {
    let today: Int
    let days: Int
    let path: Path
    let weekday: (Int) -> String
    private static let mark: CGFloat = 36

    private var shown: [Int] { days <= 6 ? Array(1..<days) : [1, 2, 3] }

    var body: some View {
        HStack(alignment: .top, spacing: 0) {
            column(String(localized: "Today"), strong: true) {
                Circle().fill(Palette.fill(for: path)).frame(width: 32, height: 32)
            }
            ForEach(shown, id: \.self) { offset in
                column(weekday(today + offset)) {
                    Circle().fill(Palette.card).strokeBorder(Palette.disabledMark, lineWidth: Stroke.selected)
                        .frame(width: 24, height: 24)
                }
            }
            if days > 6 {
                column("") { Image(systemName: "ellipsis").font(.body.weight(.bold)).foregroundStyle(Palette.inkSecondary) }
            }
            column(weekday(today + days), strong: true) {
                Image(systemName: "flag.fill").font(.title2).foregroundStyle(Palette.accent(for: path))
            }
        }
        .padding(.vertical, Inset.row)
        .padding(.horizontal, Space.tight)
        .background(Palette.ground, in: RoundedRectangle(cornerRadius: Metrics.chipCardRadius))
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("One stone for each day, then the flag")
    }

    private func column(_ label: String, strong: Bool = false, @ViewBuilder _ mark: () -> some View) -> some View {
        VStack(spacing: Space.tight) {
            mark().frame(height: Self.mark)
            Text(label).typography(.caption).foregroundStyle(strong ? Palette.ink : Palette.inkSecondary)
                .lineLimit(1).minimumScaleFactor(0.7)
        }
        .frame(maxWidth: .infinity)
    }
}

// MARK: - The day itself (board 148)

/// The opening line, once, out loud. It isn't a step: nothing is counted, saved or paid for.
struct OpeningLineView: View {
    let line: String
    let path: Path
    var situation: PracticeSituation = .presentation
    let onSaid: () -> Void
    @State private var said = false
    /// Another first sentence for this talk. For this page only.
    @State private var own: String?
    @State private var editingLine = false
    @Environment(\.dismiss) private var dismiss
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        ZStack {
            if said {
                AskPage(done: 1, total: 1, path: path, mood: .determined, pipSize: PipSize.hero) {
                    AnyView(VStack(spacing: Space.close) {
                        Text(situation == .boundary ? "You've practised." : "You're ready.").typography(.display).accessibilityAddTraits(.isHeader)
                        Text(situation == .boundary ? "You can choose whether and when to have the conversation." : "You've said it before. Now say it to them.")
                            .typography(.body).foregroundStyle(Palette.inkSecondary)
                    })
                } answers: {
                    PrimaryButton(title: situation == .boundary ? String(localized: "Done") : String(localized: "I'm going in"), path: path) { onSaid(); dismiss() }
                }
                .transition(.opacity)
            } else {
                AskPage(done: 0, total: 1, path: path, onBack: { dismiss() }, mood: .speaking, pipSize: PipSize.hero) {
                    AnyView(VStack(spacing: Space.beside) {
                        Text("Say it out loud, once").typography(.label).foregroundStyle(Palette.accent(for: path))
                        Text("\u{201C}\(own ?? line)\u{201D}").typography(.display).accessibilityAddTraits(.isHeader)
                    })
                } answers: {
                    PrimaryButton(title: String(localized: "I said it"), path: path) {
                        withAnimation(Motion.change(reduceMotion)) { said = true }
                    }
                    QuietButton(title: "Use another line") { editingLine = true }
                }
                .transition(.opacity)
            }
        }
        .foregroundStyle(Palette.ink)
        .background(Palette.ground.ignoresSafeArea())
        .haptic(.finish, trigger: said)
        .sheet(isPresented: $editingLine) { OwnLineTray(line: own ?? line, path: path) { own = $0 } }
    }
}
