import SwiftUI

/// "Your climb is ready" (DESIGN.md 24): the trail, and a few facts about this climb. Each is something
/// the app really did with an answer. They settle in one after another, and nothing waits for them.
struct ClimbFact {
    let picture: ClimbPicture.Kind
    let text: String
}

struct ClimbReadyView: View {
    let progress: PathProgress
    let path: Path
    let facts: [ClimbFact]
    var mood: PipView.Mood = .happy
    /// Nil once it's saved: there's nothing to go back to.
    var onBack: (() -> Void)?
    let action: String
    let onAction: () -> Void
    var onLater: (() -> Void)?

    @State private var shown = 0
    @State private var hops = 0
    @State private var panelTop: CGFloat = .infinity
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.accessibilityVoiceOverEnabled) private var voiceOver
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @AccessibilityFocusState private var titleFocused: Bool

    /// With VoiceOver, very large text or Reduce Motion every fact is there from the start.
    private var untimed: Bool { voiceOver || reduceMotion || dynamicTypeSize.isAccessibilitySize }

    var body: some View {
        Group {
            if dynamicTypeSize.isAccessibilitySize { largeText } else { trail }
        }
        .haptic(.finishSoftly, trigger: hops)
        .onAppear { titleFocused = true }
        .task {
            guard !untimed else { shown = facts.count; return }
            hops += 1
            while shown < facts.count {
                do { try await Task.sleep(for: .seconds(Motion.factPause)) } catch { return }
                withAnimation(Motion.finish(reduceMotion)) { shown += 1 }
            }
        }
    }

    private var title: some View {
        Text("Your climb is ready").typography(.display)
            .fixedSize(horizontal: false, vertical: true)
            .accessibilityAddTraits(.isHeader)
            .accessibilityFocused($titleFocused)
    }

    /// Very large text gets one scrolling page, like the questions before it, instead of the trail.
    private var largeText: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: Space.peer) {
                if let onBack { BackButton(action: onBack) }
                PipView(size: PipSize.large, mood: mood).frame(maxWidth: .infinity)
                title
                list
                buttons
            }
            .padding(.horizontal, Inset.page)
            .padding(.vertical, Space.close)
        }
    }

    private var trail: some View {
        ZStack(alignment: .top) {
            TrailScene(progress: progress, path: path, celebration: hops, floor: panelTop, pipMood: mood)
                .ignoresSafeArea()
                // Drawn stops, chips and Pip are one picture, named as on the Climb.
                .accessibilityElement(children: .ignore)
                .accessibilityLabel("Trail, with Pip on step \(progress.completedCount + 1)")
                .accessibilityIdentifier("trailScene")
            VStack(spacing: 0) {
                if let onBack {
                    BackButton(action: onBack)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(.horizontal, Inset.page)
                }
                Spacer(minLength: 0)
                // In the card, where the summit can never sit behind it.
                VStack(alignment: .leading, spacing: Space.peer) {
                    title
                    list
                    buttons
                }
                .padding(.horizontal, Inset.card).padding(.top, Inset.card).padding(.bottom, Space.close)
                .cardSurface(.raised)
                .padding(.horizontal, Inset.page)
                .padding(.bottom, Space.close)
                .onGeometryChange(for: CGFloat.self) { $0.frame(in: .global).minY } action: { panelTop = $0 }
            }
        }
    }

    private var list: some View {
        VStack(alignment: .leading, spacing: Space.beside) {
            ForEach(facts.indices, id: \.self) { index in
                let on = index < shown || untimed
                HStack(alignment: dynamicTypeSize.isAccessibilitySize ? .top : .center, spacing: Space.beside) {
                    ClimbPicture(kind: facts[index].picture).scaleEffect(on ? 1 : 0.6)
                    Text(facts[index].text).typography(.label).fixedSize(horizontal: false, vertical: true)
                }
                // The room is there from the start, so the card and its buttons never move.
                .opacity(on ? 1 : 0)
                .accessibilityElement(children: .combine)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private var buttons: some View {
        VStack(spacing: Space.close) {
            PrimaryButton(title: action, path: path, action: onAction)
            if let onLater { QuietButton(title: "Start later", action: onLater) }
        }
    }
}

extension EventPlan {
    /// What the answers changed, and what's free.
    func facts(today: Int, curriculum: Curriculum) -> [ClimbFact] {
        let count = challengeIDs.count
        var facts: [ClimbFact] = []
        if let eventDay {
            let days = eventDay - today
            let pace = if count == 1 {
                days <= 0 ? String(localized: "It's today, so one small step") : String(localized: "One day, so one small step")
            } else if days == count {
                String(localized: "\(days) days, so \(count) small steps")
            } else {
                String(localized: "\(count) small steps, with days to spare")
            }
            facts.append(ClimbFact(picture: .days, text: pace))
        } else {
            facts.append(ClimbFact(picture: .days, text: String(localized: "\(count) small steps, one a day")))
        }
        let picked = curriculum.worrySteps(in: self)
        if let worry, picked > 0 {
            let help = switch worry {
            case .forgetting: String(localized: "\(picked) for forgetting what to say")
            case .shaking: String(localized: "\(picked) for a shaking voice")
            case .judged: situation == .boundary ? String(localized: "\(picked) for handling their reaction") : String(localized: "\(picked) for people judging you")
            case .questions: situation == .boundary ? String(localized: "\(picked) for handling responses") : String(localized: "\(picked) for hard questions")
            }
            facts.append(ClimbFact(picture: .own, text: help))
        }
        facts.append(ClimbFact(picture: .paths, text: String(localized: "Easiest first: one line, alone")))
        if let last = curriculum.endsWithRunThrough(self) {
            facts.append(ClimbFact(picture: .summit, text: last ? String(localized: "The full run-through comes last") : String(localized: "A full run-through near the end")))
        }
        facts.append(ClimbFact(picture: .camp, text: count == 1 ? String(localized: "Two minutes, and it's free")
                               : count <= 7 ? String(localized: "All of them are free") : String(localized: "The first 7 are free")))
        return facts
    }
}
