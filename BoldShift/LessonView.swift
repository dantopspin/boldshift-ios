import SwiftUI

/// One minute with Pip before a step (DESIGN.md 33, boards 188–194): an idea, three ways to try it,
/// and why it works. One thing a page, nothing scored, and the step is always one tap away.

extension Skill {
    var title: String {
        switch self {
        case .settling: String(localized: "Settling in")
        case .exchanges: String(localized: "Small exchanges")
        case .reaching: String(localized: "Reaching out")
        case .starting: String(localized: "Starting a conversation")
        case .asking: String(localized: "Asking a question")
        case .keeping: String(localized: "Keeping a chat going")
        case .listening: String(localized: "Listening well")
        case .sharing: String(localized: "Sharing about yourself")
        case .thanking: String(localized: "Showing appreciation")
        case .ending: String(localized: "Ending a conversation")
        case .time: String(localized: "Taking your time")
        case .clearly: String(localized: "Speaking clearly")
        case .point: String(localized: "Making a point")
        case .explaining: String(localized: "Explaining simply")
        case .opening: String(localized: "Opening and closing")
        case .recovering: String(localized: "Finding your way back")
        case .answering: String(localized: "Answering questions")
        case .presenting: String(localized: "Speaking to an audience")
        case .preparing: String(localized: "Preparing what to say")
        case .unscripted: String(localized: "Speaking without a script")
        case .joining: String(localized: "Speaking up")
        case .choosing: String(localized: "Choosing for yourself")
        case .wanting: String(localized: "Saying what you want")
        case .requesting: String(localized: "Making a request")
        case .declining: String(localized: "Saying no")
        case .limits: String(localized: "Setting a limit")
        case .disagreeing: String(localized: "Disagreeing kindly")
        case .clearing: String(localized: "Clearing things up")
        case .middle: String(localized: "Finding a middle way")
        case .feedback: String(localized: "Giving and using feedback")
        }
    }
}

struct LessonView: View {
    let lesson: Lesson
    let path: Path
    /// In setup there's a question to go back to, and the bar carries on from it.
    var onBack: (() -> Void)?
    /// Back to the step, with nothing taken.
    let onClose: () -> Void
    /// The choice they take with them.
    let onTake: (Int) -> Void
    private enum Page: Int { case idea, tryIt, why }
    @State private var page = Page.idea
    @State private var chosen: Int?
    /// Pip's answer waits a beat, as in a real chat.
    @State private var answered = false
    @State private var taken = 0
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @AccessibilityFocusState private var titleFocused: Bool

    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: Space.beside) {
                if let onBack {
                    BackButton { page == .idea ? onBack() : go(page == .why ? .tryIt : .idea) }
                } else {
                    CloseButton(label: "Back to the step", action: onClose)
                }
                // In setup the whole lesson is the third part, after the two questions.
                SegmentBar(done: onBack == nil ? page.rawValue : 2, current: onBack == nil ? page.rawValue : 2, path: path,
                           label: onBack == nil ? "Lesson progress" : "Setup progress")
            }
            .padding(.horizontal, Inset.page)
            .padding(.top, Space.close)
            ZStack {
                switch page {
                case .idea: idea.transition(.opacity)
                case .tryIt: tryIt.transition(.opacity)
                case .why: why.transition(.opacity)
                }
            }
        }
        .foregroundStyle(Palette.ink)
        .background(Palette.ground.ignoresSafeArea())
        .haptic(.finish, trigger: taken)
        .onAppear { titleFocused = true }
    }

    private func go(_ next: Page) {
        withAnimation(Motion.change(reduceMotion)) { page = next }
        titleFocused = true
    }

    /// Words above, centred when there's room; the buttons stay at the bottom.
    private func layout<Words: View, Actions: View>(@ViewBuilder _ words: @escaping (CGSize) -> Words,
                                                    @ViewBuilder actions: () -> Actions) -> some View {
        VStack(spacing: Space.beside) {
            GeometryReader { geometry in
                ScrollView {
                    words(geometry.size)
                        .padding(.horizontal, Inset.page)
                        .padding(.vertical, Space.peer)
                        .frame(maxWidth: .infinity, minHeight: geometry.size.height)
                }
                .scrollBounceBehavior(.basedOnSize)
            }
            VStack(spacing: Space.close) { actions() }
                .padding(.horizontal, Inset.page)
                .padding(.bottom, Space.tight)
        }
    }

    // MARK: The idea (board 189)

    private var idea: some View {
        layout { size in
            VStack(spacing: Space.section) {
                TouchPip(size: min(PipSize.hero, max(PipSize.medium, size.height * 0.36)), mood: .curious, moment: .lesson)
                VStack(spacing: Space.beside) {
                    Eyebrow("The idea")
                    Text(lesson.idea).typography(.display).accessibilityAddTraits(.isHeader)
                        .accessibilityFocused($titleFocused).accessibilityIdentifier("lesson.idea")
                    Text(lesson.more).typography(.body).foregroundStyle(Palette.inkSecondary)
                }
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
            }
        } actions: {
            PrimaryButton(title: String(localized: "Try it with Pip"), path: path) { go(.tryIt) }
            QuietButton(title: "Skip to the step", action: onClose)
        }
    }

    // MARK: Three ways, none of them wrong (board 190)

    private var tryIt: some View {
        layout { _ in
            VStack(alignment: .leading, spacing: Space.section) {
                PipBubble(text: lesson.prompt, mood: .happy).accessibilityFocused($titleFocused)
                Spacer(minLength: 0)
                VStack(alignment: .leading, spacing: Space.beside) {
                    Eyebrow("Pick one")
                    AnswerList(options: lesson.choices.indices.map { ($0, lesson.choices[$0].text) }, selected: chosen, path: path,
                               identifier: "lesson.choice") { index in
                        chosen = index
                        answered = false
                        go(.why)
                    }
                    // It scrolls with the answers, so it never covers them at large text sizes.
                    Text("Any of these is fine. Nothing is recorded or scored.").typography(.caption).foregroundStyle(Palette.inkSecondary)
                        .multilineTextAlignment(.center)
                        .fixedSize(horizontal: false, vertical: true)
                        .frame(maxWidth: .infinity)
                        .padding(.top, Space.close)
                }
            }
        } actions: {
            EmptyView()
        }
    }

    // MARK: Pip's answer, and why it works (board 191)

    @ViewBuilder private var why: some View {
        if let chosen, lesson.choices.indices.contains(chosen) {
            let choice = lesson.choices[chosen]
            layout { _ in
                VStack(alignment: .leading, spacing: Space.section) {
                    VStack(spacing: Space.beside) {
                        Text(choice.text).typography(.button).foregroundStyle(Palette.onAction)
                            .padding(.horizontal, Inset.button).padding(.vertical, Inset.row)
                            .background(Palette.action(for: path), in: UnevenRoundedRectangle(
                                topLeadingRadius: Metrics.bubbleRadius, bottomLeadingRadius: Metrics.bubbleRadius,
                                bottomTrailingRadius: Metrics.bubbleTailRadius, topTrailingRadius: Metrics.bubbleRadius))
                            .fixedSize(horizontal: false, vertical: true)
                            .padding(.leading, Space.hero)
                            .frame(maxWidth: .infinity, alignment: .trailing)
                            .accessibilityLabel("You: \(choice.text)")
                        PipBubble(text: choice.reply, mood: .encouraging)
                            .opacity(answered ? 1 : 0)
                            .accessibilityFocused($titleFocused)
                    }
                    VStack(alignment: .leading, spacing: Space.close) {
                        Eyebrow("Why it works")
                        Text(lesson.why).typography(.title).accessibilityAddTraits(.isHeader)
                        Text(lesson.because).typography(.body).foregroundStyle(Palette.inkSecondary)
                    }
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(Inset.card)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(Palette.goldTint, in: RoundedRectangle(cornerRadius: Metrics.cardRadius))
                    .opacity(answered ? 1 : 0)
                    Spacer(minLength: 0)
                }
            } actions: {
                PrimaryButton(title: choice.isSpoken ? String(localized: "Take this line with me") : String(localized: "Take this with me"), path: path) {
                    taken += 1
                    onTake(chosen)
                }
                QuietButton(title: "Try another") { go(.tryIt) }
            }
            .task(id: chosen) {
                do { try await Task.sleep(for: .seconds(reduceMotion ? 0 : Motion.replyPause)) } catch { return }
                withAnimation(Motion.change(reduceMotion)) { answered = true }
            }
        }
    }
}

extension Lesson.Choice {
    /// A line to say, rather than something to do.
    var isSpoken: Bool { text.hasPrefix("\u{201C}") }
}

/// On the step's page: the way into its lesson, then what they took from it (boards 188 and 192).
struct LessonCard: View {
    let choice: String?
    let path: Path
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: Space.beside) {
                if choice == nil {
                    IconTile(kind: .practice, path: path)
                } else {
                    SparkleShape().fill(Palette.gold).frame(width: 18, height: 18).accessibilityHidden(true)
                }
                VStack(alignment: .leading, spacing: Space.tight) {
                    if let choice {
                        Text(choice.hasPrefix("\u{201C}") ? "Your line" : "Your plan").typography(.caption).foregroundStyle(Palette.goldText)
                        Text(choice).typography(.label)
                    } else {
                        Text("Learn it with Pip first").typography(.label)
                        Text("One minute, just the two of you").typography(.caption).foregroundStyle(Palette.inkSecondary)
                    }
                }
                .multilineTextAlignment(.leading)
                .fixedSize(horizontal: false, vertical: true)
                Spacer(minLength: 0)
                Image(systemName: "chevron.right").font(.footnote.weight(.bold)).foregroundStyle(Palette.disabledMark)
                    .accessibilityHidden(true)
            }
            .foregroundStyle(Palette.ink)
            .padding(Inset.row)
            .frame(minHeight: Metrics.rowHeight)
            .background(choice == nil ? Palette.card : Palette.goldTint, in: RoundedRectangle(cornerRadius: Metrics.chipCardRadius))
            .contentShape(Rectangle())
        }
        .buttonStyle(PressableButtonStyle())
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("start.lesson")
    }
}

/// Something they already have, back when it's useful: an earlier idea, or a line of their own (board 194).
struct KeptCard: View {
    let title: LocalizedStringKey
    let text: String
    var body: some View {
        HStack(spacing: Space.beside) {
            SparkleShape().fill(Palette.gold).frame(width: 18, height: 18).accessibilityHidden(true)
            VStack(alignment: .leading, spacing: Space.tight) {
                Text(title).typography(.caption).foregroundStyle(Palette.goldText)
                Text(text).typography(.label)
            }
            .fixedSize(horizontal: false, vertical: true)
        }
        .padding(Inset.row)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Palette.goldTint, in: RoundedRectangle(cornerRadius: Metrics.chipCardRadius))
        .accessibilityElement(children: .combine)
    }
}

/// The result names what was practised, and how many times it has been (board 193).
struct SkillRow: View {
    let skill: Skill
    let times: Int
    var body: some View {
        ViewThatFits(in: .horizontal) {
            HStack(spacing: Space.beside) { words; Spacer(minLength: 0); count }
            VStack(alignment: .leading, spacing: Space.tight) { words; count }
        }
        .padding(Inset.button)
        .frame(maxWidth: .infinity, alignment: .leading)
        .cardSurface()
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("result.skill")
    }
    private var words: some View {
        VStack(alignment: .leading, spacing: Space.tight) {
            Text("Skill you practised").typography(.caption).foregroundStyle(Palette.inkSecondary)
            Text(skill.title).typography(.cardTitle)
        }
    }
    private var count: some View {
        Text(times <= 1 ? "First time" : "\(times) times now").typography(.label).foregroundStyle(Palette.goldText)
    }
}

extension PickReason {
    var line: LocalizedStringKey {
        switch self {
        case .newSkill(let skill): "Something new to practise: \(skill.title)."
        case .goal(let skill, let situation):
            switch situation {
            case .conversation: "For the conversations you want to practise: \(skill.title)."
            case .group: "For speaking in groups: \(skill.title)."
            case .call: "For your next call: \(skill.title)."
            case .presentation: "For your presentations: \(skill.title)."
            case .boundary: "For setting boundaries: \(skill.title)."
            case .interview: "For your interviews: \(skill.title)."
            }
        case .lessPractised(let skill, _): "A skill you have practised less: \(skill.title)."
        case .notSince(let skill, let step): "You last practised this on step \(step): \(skill.title)."
        case .followsFirst(let because): "\(because)"
        }
    }
}
