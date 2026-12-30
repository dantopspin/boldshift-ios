import SwiftUI

/// One line of the climb being made: what's happening, then the fact it leaves behind.
/// Every fact is something the app really did with an answer (DESIGN.md 24).
struct MakingLine: Equatable {
    let doing: String
    let fact: String
}

extension MakingLine {
    /// For an event, from the plan itself.
    static func lines(for plan: EventPlan, today: Int, curriculum: Curriculum) -> [MakingLine] {
        let count = plan.challengeIDs.count
        var lines: [MakingLine] = []
        if let day = plan.eventDay {
            let days = day - today
            let fact = if count == 1 {
                days <= 0 ? String(localized: "It's today, so one small step") : String(localized: "One day, so one small step")
            } else if days == count {
                String(localized: "\(days) days, so \(count) small steps")
            } else {
                String(localized: "\(count) small steps, with days to spare")
            }
            lines.append(MakingLine(doing: String(localized: "Counting the days"), fact: fact))
        } else {
            lines.append(MakingLine(doing: String(localized: "Setting the pace"), fact: String(localized: "\(count) small steps, one a day")))
        }
        let picked = curriculum.worrySteps(in: plan)
        if let worry = plan.worry, picked > 0 {
            let fact = switch worry {
            case .forgetting: String(localized: "\(picked) for forgetting what to say")
            case .shaking: String(localized: "\(picked) for a shaking voice")
            case .judged: plan.situation == .boundary ? String(localized: "\(picked) for handling their reaction") : String(localized: "\(picked) for people judging you")
            case .questions: plan.situation == .boundary ? String(localized: "\(picked) for handling responses") : String(localized: "\(picked) for hard questions")
            }
            lines.append(MakingLine(doing: String(localized: "Choosing steps for your worry"), fact: fact))
        }
        lines.append(MakingLine(doing: String(localized: "Putting the easiest first"), fact: String(localized: "Easiest first: say one line, alone")))
        if let last = curriculum.endsWithRunThrough(plan) {
            lines.append(MakingLine(doing: String(localized: "Placing the full run-through"),
                                    fact: last ? String(localized: "The full run-through comes last") : String(localized: "A full run-through near the end")))
        }
        return lines
    }

    /// For the everyday climb, from the setup answers.
    static func lines(path: Path, situation: PracticeSituation?, preference: StartingPreference, firstStep: Challenge?) -> [MakingLine] {
        var lines = [MakingLine(doing: String(localized: "Opening your path"), fact: String(localized: "\(path.title), in 60 small steps"))]
        if situation != nil {
            lines.append(MakingLine(doing: String(localized: "Finding practice for you"), fact: String(localized: "Your situation comes first in Practice")))
        }
        let pace = switch preference {
        case .gentle: String(localized: "Gentle versions to start")
        case .standard: String(localized: "Standard steps, about 5 minutes")
        case .stretch: String(localized: "Standard steps, with time to practise")
        }
        lines.append(MakingLine(doing: String(localized: "Fitting it into your day"), fact: pace))
        if let firstStep {
            lines.append(MakingLine(doing: String(localized: "Choosing your first step"), fact: String(localized: "First: \(firstStep.title)")))
        }
        return lines
    }
}

/// The climb being made, between the last question and the climb itself (boards 118–121).
/// It takes about four seconds and a tap skips it: the plan is made at once, so this only
/// shows what the answers changed. With VoiceOver or very large text nothing is timed:
/// every line is there from the start, with a button to go on.
struct MakingClimbView: View {
    let path: Path
    let lines: [MakingLine]
    let onDone: () -> Void

    @ScaledMetric(relativeTo: .title2) private var mark: CGFloat = 28
    @State private var done = 0
    @State private var skippable = false
    @State private var left = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.accessibilityVoiceOverEnabled) private var voiceOver
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @AccessibilityFocusState private var titleFocused: Bool

    private var untimed: Bool { voiceOver || dynamicTypeSize.isAccessibilitySize }
    private var ready: Bool { done >= lines.count }

    var body: some View {
        GeometryReader { geometry in
            VStack(spacing: Space.close) {
                ScrollView {
                    VStack(alignment: .leading, spacing: Space.section) {
                        MakingScene(path: path, done: done, total: lines.count)
                            .frame(maxWidth: .infinity)
                            .frame(maxHeight: geometry.size.height * 0.42)
                            .accessibilityHidden(true)
                        Text(ready ? "Your climb is ready" : "Making your climb")
                            .typography(.display)
                            .accessibilityAddTraits(.isHeader)
                            .accessibilityFocused($titleFocused)
                        VStack(alignment: .leading, spacing: Space.peer) {
                            ForEach(lines.indices, id: \.self) { row($0) }
                        }
                    }
                    .padding(.horizontal, Inset.page)
                    .padding(.vertical, Space.close)
                }
                .scrollBounceBehavior(.basedOnSize)
                if untimed {
                    PrimaryButton(title: String(localized: "See your climb"), path: path, action: leave)
                        .padding(.horizontal, Inset.page)
                        .padding(.bottom, Space.close)
                }
            }
        }
        .overlay {
            if !untimed {
                Button(action: leave) { Color.clear.contentShape(Rectangle()) }
                    .buttonStyle(.plain)
                    .disabled(!skippable)
                    .accessibilityLabel("Skip to your climb")
            }
        }
        .haptic(.finishSoftly, trigger: ready) { _, now in now }
        .task(id: untimed) { await run() }
    }

    private func row(_ index: Int) -> some View {
        let isDone = index < done
        // The mark grows with the text, and stays by the first line when a fact wraps.
        return HStack(alignment: .firstTextBaseline, spacing: Space.beside) {
            ZStack {
                if isDone {
                    Image(systemName: "checkmark.circle.fill").font(.title2.weight(.bold))
                        .foregroundStyle(Palette.onAction, Palette.action(for: path))
                        .transition(reduceMotion ? .opacity : .scale(scale: 0.6).combined(with: .opacity))
                } else if index == done {
                    // A spinner has no baseline of its own, so it borrows the empty mark's and stays by the words.
                    Image(systemName: "circle").font(.title2).hidden()
                        .overlay { ProgressView().tint(Palette.accent(for: path)) }
                } else {
                    Image(systemName: "circle").font(.title2).foregroundStyle(Palette.disabledMark)
                }
            }
            .frame(width: mark)
            .accessibilityHidden(true)
            Text(isDone ? lines[index].fact : lines[index].doing)
                .typography(.cardTitle)
                .foregroundStyle(index <= done ? Palette.ink : Palette.inkSecondary)
                .fixedSize(horizontal: false, vertical: true)
                .contentTransition(.opacity)
        }
        .frame(minHeight: 28)
        .accessibilityElement(children: .combine)
    }

    private func run() async {
        if untimed {
            done = lines.count
            titleFocused = true
            return
        }
        do {
            // A second tap on the last answer mustn't skip this.
            try await Task.sleep(for: .seconds(Motion.makingLine / 2))
            skippable = true
            try await Task.sleep(for: .seconds(Motion.makingLine / 2))
            while done < lines.count {
                withAnimation(Motion.finish(reduceMotion)) { done += 1 }
                try await Task.sleep(for: .seconds(Motion.makingLine))
            }
        } catch { return }
        leave()
    }

    private func leave() {
        guard !left else { return }
        left = true
        onDone()
    }
}

/// The climb in small: one stone for each line, and Pip on the last one that's lit.
private struct MakingScene: View {
    let path: Path
    let done: Int
    let total: Int
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private static let page = CGSize(width: 350, height: 320)
    /// How far up the trail the last stone sits; the flag is at the end.
    private static let top: CGFloat = 0.72
    private static let trail: SwiftUI.Path = {
        var path = SwiftUI.Path()
        path.move(to: CGPoint(x: 56, y: 294))
        path.addCurve(to: CGPoint(x: 112, y: 266), control1: CGPoint(x: 84, y: 288), control2: CGPoint(x: 96, y: 274))
        path.addCurve(to: CGPoint(x: 172, y: 230), control1: CGPoint(x: 128, y: 258), control2: CGPoint(x: 154, y: 244))
        path.addCurve(to: CGPoint(x: 220, y: 184), control1: CGPoint(x: 190, y: 216), control2: CGPoint(x: 208, y: 204))
        path.addCurve(to: CGPoint(x: 246, y: 136), control1: CGPoint(x: 232, y: 164), control2: CGPoint(x: 232, y: 152))
        path.addCurve(to: CGPoint(x: 306, y: 74), control1: CGPoint(x: 260, y: 120), control2: CGPoint(x: 292, y: 104))
        return path
    }()

    private func part(_ count: Int) -> CGFloat { total == 0 ? 0 : Self.top * CGFloat(count) / CGFloat(total) }
    private func spot(_ count: Int) -> CGPoint {
        count == 0 ? CGPoint(x: 56, y: 298) : Self.trail.trimmedPath(from: 0, to: part(count)).currentPoint ?? .zero
    }

    var body: some View {
        GeometryReader { geometry in
            let s = geometry.size.width / Self.page.width
            let ready = done >= total
            ZStack(alignment: .topLeading) {
                Canvas { context, _ in
                    context.scaleBy(x: s, y: s)
                    context.fill(SwiftUI.Path(CGRect(origin: .zero, size: Self.page)),
                                 with: .linearGradient(Gradient(colors: [Palette.skyTop, Palette.skyBottom]), startPoint: .zero, endPoint: CGPoint(x: 0, y: 320)))
                    var far = SwiftUI.Path()
                    far.move(to: CGPoint(x: 0, y: 270))
                    far.addQuadCurve(to: CGPoint(x: 110, y: 208), control: CGPoint(x: 60, y: 236))
                    far.addQuadCurve(to: CGPoint(x: 214, y: 116), control: CGPoint(x: 170, y: 170))
                    far.addLine(to: CGPoint(x: 286, y: 60))
                    far.addQuadCurve(to: CGPoint(x: 314, y: 62), control: CGPoint(x: 300, y: 50))
                    far.addLines([CGPoint(x: 314, y: 62), CGPoint(x: 350, y: 96), CGPoint(x: 350, y: 320), CGPoint(x: 0, y: 320), CGPoint(x: 0, y: 270)])
                    context.fill(far, with: .color(Palette.hillMid))
                    var near = SwiftUI.Path()
                    near.move(to: CGPoint(x: 0, y: 300))
                    near.addQuadCurve(to: CGPoint(x: 200, y: 262), control: CGPoint(x: 110, y: 250))
                    near.addQuadCurve(to: CGPoint(x: 350, y: 214), control: CGPoint(x: 290, y: 274))
                    near.addLine(to: CGPoint(x: 350, y: 320)); near.addLine(to: CGPoint(x: 0, y: 320)); near.closeSubpath()
                    context.fill(near, with: .color(Palette.hillSlope))
                }
                let road = Self.trail.applying(CGAffineTransform(scaleX: s, y: s))
                road.stroke(Palette.road, style: StrokeStyle(lineWidth: 16 * s, lineCap: .round))
                road.trim(from: 0, to: part(done))
                    .stroke(Palette.accent(for: path), style: StrokeStyle(lineWidth: 6 * s, lineCap: .round))
                    .opacity(done == 0 ? 0 : 1)
                ForEach(0..<total, id: \.self) { index in
                    let place = spot(index + 1), lit = index < done
                    ZStack {
                        Ellipse().fill(lit ? Palette.platformSide : Palette.stopSide).offset(y: 5 * s)
                        Ellipse().fill(lit ? Palette.gold : Palette.stone)
                    }
                    .frame(width: 42 * s, height: 18 * s)
                    .position(x: place.x * s, y: place.y * s)
                }
                Capsule().fill(Palette.pole).frame(width: 4 * s, height: 56 * s).position(x: 314 * s, y: 42 * s)
                Pennant().fill(ready ? Palette.pipOrange : Palette.stopSide)
                    .overlay { Pennant().stroke(Palette.pole, style: StrokeStyle(lineWidth: 3 * s, lineJoin: .round)) }
                    .frame(width: 26 * s, height: 18 * s)
                    .position(x: 327 * s, y: (ready ? 25 : 53) * s)
                let feet = spot(done), side: CGFloat = 113
                PipView(size: side * s, mood: ready ? .celebrating : .happy, part: .whole)
                    .keyframeAnimator(initialValue: CGFloat.zero, trigger: reduceMotion ? 0 : done) { pip, lift in
                        pip.offset(y: lift * s)
                    } keyframes: { _ in
                        SpringKeyframe(-22, duration: 0.18)
                        SpringKeyframe(0, duration: 0.24)
                    }
                    .position(x: feet.x * s, y: (feet.y - side * 0.4) * s)
                    // Reduce Motion: Pip fades from stone to stone instead of travelling.
                    .id(reduceMotion ? done : 0)
                    .transition(.opacity)
            }
        }
        .aspectRatio(Self.page.width / Self.page.height, contentMode: .fit)
        .clipShape(RoundedRectangle(cornerRadius: Metrics.cardRadius))
        .overlay { RoundedRectangle(cornerRadius: Metrics.cardRadius).strokeBorder(Palette.hairline, lineWidth: Stroke.hairline) }
    }
}

private struct Pennant: Shape {
    func path(in rect: CGRect) -> SwiftUI.Path {
        var path = SwiftUI.Path()
        path.move(to: CGPoint(x: rect.minX, y: rect.minY))
        path.addLine(to: CGPoint(x: rect.maxX, y: rect.midY))
        path.addLine(to: CGPoint(x: rect.minX, y: rect.maxY))
        path.closeSubpath()
        return path
    }
}
