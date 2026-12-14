import SwiftUI

struct ClimbView: View {
    let model: AppModel
    let profile: Profile
    private enum ViewMode: String, CaseIterable { case trail = "Trail", map = "Map" }
    @State private var mode: ViewMode = .trail
    @State private var showingPro = false
    private var progress: PathProgress { profile.progress(for: profile.selectedPath) }
    private struct CompletionFeedback: Equatable {
        let path: Path
        let count: Int
    }
    private var completionFeedback: CompletionFeedback {
        CompletionFeedback(path: profile.selectedPath, count: progress.completedCount)
    }

    var body: some View {
        TimelineView(.periodic(from: .now, by: 60)) { context in
            ScrollView {
                VStack(alignment: .leading, spacing: Metrics.large) {
                    Text(profile.selectedPath.title).typography(.display)
                    Text("\(progress.completedCount) of 60 steps completed")
                        .typography(.body)
                    Picker("Journey view", selection: $mode) {
                        ForEach(ViewMode.allCases, id: \.self) { value in
                            Text(value.rawValue).tag(value)
                        }
                    }
                    .pickerStyle(.segmented)
                    JourneyCamera(progress: progress, path: profile.selectedPath,
                                  today: model.day(for: profile, date: context.date), overview: mode == .map)
                        .id(profile.selectedPath)
                    if let today = model.day(for: profile, date: context.date) {
                        challengeSection(today: today)
                    } else {
                        Text("Today's date couldn't be worked out. Your progress is safe.")
                    }
                    if mode == .map {
                        JourneyMap(model: model, profile: profile)
                            .id(profile.selectedPath)
                    }
                }
                .padding(Metrics.pageInset)
            }
            .safeAreaInset(edge: .top, spacing: 0) {
                Color.clear.frame(height: 0).background(Palette.ground, ignoresSafeAreaEdges: .top)
            }
        }
        .foregroundStyle(Palette.ink)
        .background(Palette.ground.ignoresSafeArea())
        .disabled(model.busy)
        .haptic(.success, trigger: completionFeedback) { old, new in
            old.path == new.path && new.count == old.count + 1
        }
        .sheet(isPresented: $showingPro) { ProView(purchases: model.purchases, path: profile.selectedPath) }
    }

    @ViewBuilder private func challengeSection(today: Int) -> some View {
        switch progress.availability(today: today, entitled: model.purchases.hasPro) {
        case .summit:
            Text("You reached the summit.").typography(.title)
            if progress.completions.last?.dayOrdinal == today { completionCard }
        case .clockBehind:
            Text("Your progress is safe.").typography(.title)
            Text("The current date is earlier than your last saved step. Check your device date or come back later.")
                .typography(.body)
        case .completeToday:
            completionCard
        case .locked:
            if model.purchases.checked {
                Text("Your free steps are complete.").typography(.title)
                Text("You can keep practicing and review your progress.")
                PrimaryButton(title: String(localized: "Explore Pro"), path: profile.selectedPath) { showingPro = true }
            } else {
                ProgressView("Checking access")
            }
            if progress.attempt != nil {
                Button("Stop current exercise") {
                    Task { await model.deferAttempt(path: profile.selectedPath) }
                }.frame(minHeight: Metrics.minTapTarget)
            }
        case .ready:
            if let challenge = model.next(for: profile) {
                ChallengeCard(model: model, challenge: challenge, progress: progress,
                              preference: profile.preference, today: today)
                    .id(challenge.id)
            }
        }
    }

    private var completionCard: some View {
        VStack(alignment: .leading, spacing: Metrics.medium) {
            Label("Your step is complete.", systemImage: "checkmark.circle.fill")
                .typography(.title)
                .foregroundStyle(Palette.action(for: profile.selectedPath))
            Text(progress.reachedSummit ? "You can keep practicing and reflect on what you learned." : "Your next step will be here when you return.").typography(.body)
            if let last = progress.completions.last {
                Text("How challenging was it? (optional)").typography(.caption)
                ForEach([DifficultyRating.easy, .right, .hard], id: \.self) { rating in
                    Button {
                        Task { await model.rate(path: profile.selectedPath, id: last.challengeID, rating: rating) }
                    } label: {
                        HStack {
                            Text(rating == .easy ? "Too easy" : rating == .right ? "Just right" : "Too hard")
                            Spacer()
                            if last.rating == rating { Image(systemName: "checkmark").accessibilityHidden(true) }
                        }
                        .frame(minHeight: Metrics.minTapTarget)
                    }
                    .accessibilityAddTraits(last.rating == rating ? .isSelected : [])
                }
            }
        }
        .padding(Metrics.cardPadding)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Palette.card, in: RoundedRectangle(cornerRadius: Metrics.cardRadius))
    }
}

private struct ChallengeCard: View {
    let model: AppModel
    let challenge: Challenge
    let progress: PathProgress
    let preference: StartingPreference
    let today: Int
    @State private var chosen: Variant?
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private var available: [Variant] {
        [Variant.standard, .gentle, .alternative].filter { challenge.supports($0) }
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
            Text("Step \(challenge.day)").typography(.caption)
                .foregroundStyle(Palette.inkSecondary)
            Text(challenge.title).typography(.title).accessibilityAddTraits(.isHeader)
            if let active {
                Text(active.variant.title + " version").typography(.caption)
                Text(challenge.text(for: active.variant) ?? challenge.description).typography(.body)
                Text("Only practice in a safe, appropriate setting. Stop whenever you need to.")
                    .typography(.caption).foregroundStyle(Palette.inkSecondary)
                PrimaryButton(title: String(localized: "I did it"), path: challenge.path) {
                    Task { await model.complete(challenge) }
                }
                Button("Choose a different version or stop") {
                    Task { await model.deferAttempt(path: challenge.path) }
                }.frame(minHeight: Metrics.minTapTarget)
            } else {
                Text(challenge.text(for: selection) ?? challenge.description).typography(.body)
                    .id(selection)
                    .transition(.opacity)
                if available.count > 1 {
                    Picker("Practice version", selection: Binding(get: { selection }, set: { value in
                        withAnimation(reduceMotion ? nil : Motion.snappy) { chosen = value }
                    })) {
                        ForEach(available, id: \.self) { variant in
                            Text(variant.title).tag(variant)
                        }
                    }
                    .pickerStyle(.menu)
                    Text(selection == recommended ? "Suggested for your next step. You can choose another version."
                         : "Your chosen version. You can change it before starting.")
                        .typography(.caption).foregroundStyle(Palette.inkSecondary)
                }
                PrimaryButton(title: String(localized: "Start this step"), path: challenge.path) {
                    let variant = selection
                    Task { await model.begin(challenge, variant: variant) }
                }
            }
        }
        .padding(Metrics.cardPadding)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Palette.card, in: RoundedRectangle(cornerRadius: Metrics.cardRadius))
    }
}

/// Stable-size camera surface: only the artwork transitions. The challenge
/// controls do not move when the user switches between Trail and Map.
private struct JourneyCamera: View {
    let progress: PathProgress
    let path: Path
    let today: Int?
    let overview: Bool
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        VStack(alignment: .leading, spacing: Metrics.small) {
            ZStack {
                TrailScene(progress: progress, path: path)
                    .scaleEffect(overview && !reduceMotion ? Metrics.cameraFarScale : 1)
                    .opacity(overview ? 0 : 1)
                CampOverview(progress: progress, path: path)
                    .scaleEffect(!overview && !reduceMotion ? Metrics.cameraNearScale : 1)
                    .opacity(overview ? 1 : 0)
            }
            .aspectRatio(Metrics.trailAspect, contentMode: .fit)
            .clipShape(RoundedRectangle(cornerRadius: Metrics.cardRadius))
            .animation(reduceMotion ? Motion.crossFade : Motion.camera, value: overview)
            .accessibilityHidden(true)
            Text(overview ? "Eight camps. One summit." : pipMessage)
                .typography(.caption).foregroundStyle(Palette.inkSecondary)
            ViewThatFits(in: .horizontal) {
                HStack { stepLabel; Spacer(); campLabel }
                VStack(alignment: .leading, spacing: Metrics.small) { stepLabel; campLabel }
            }
            .typography(.caption)
            .foregroundStyle(Palette.inkSecondary)
            .accessibilityElement(children: .combine)
        }
    }

    private var stepLabel: some View {
        Label(progress.reachedSummit ? "Summit reached" : "Step \(progress.completedCount + 1) of 60",
              systemImage: progress.reachedSummit ? "flag.checkered" : "location.fill")
    }

    private var campLabel: some View {
        Text("\(progress.camps.filter { $0.reached && !$0.isSummit }.count) / 8 camps")
    }

    private var pipMessage: String {
        guard let today else { return "One step at a time." }
        switch progress.pipState(today: today) {
        case .firstStep: return "Every climb starts somewhere."
        case .ready: return "Ready when you are."
        case .returning: return "Welcome back. Your progress is still here."
        case .completed: return "One more step. Nice work."
        case .summit: return "Look how far you've come."
        }
    }
}

private struct CampOverview: View {
    let progress: PathProgress
    let path: Path

    var body: some View {
        Canvas { context, size in
            let w = size.width, h = size.height
            let bounds = CGRect(origin: .zero, size: size)
            context.fill(SwiftUI.Path(bounds), with: .linearGradient(Gradient(colors: [Palette.skyTop, Palette.skyBottom]),
                startPoint: .zero, endPoint: CGPoint(x: 0, y: h)))
            let positions: [(CGFloat, CGFloat)] = [(0.16,0.84),(0.38,0.78),(0.69,0.73),
                (0.82,0.57),(0.52,0.53),(0.25,0.46),(0.35,0.30),(0.61,0.25),(0.78,0.12)]
            let points = positions.map { CGPoint(x: $0.0 * w, y: $0.1 * h) }
            var route = SwiftUI.Path()
            route.move(to: points[0])
            for point in points.dropFirst() { route.addLine(to: point) }
            context.stroke(route, with: .color(Palette.roadCurb), style: StrokeStyle(lineWidth: w * 0.025, lineCap: .round, lineJoin: .round))
            var completed = SwiftUI.Path()
            completed.move(to: points[0])
            for camp in progress.camps.dropFirst() where camp.reached { completed.addLine(to: points[camp.number - 1]) }
            context.stroke(completed, with: .color(Palette.action(for: path)), style: StrokeStyle(lineWidth: w * 0.025, lineCap: .round, lineJoin: .round))
            for camp in progress.camps {
                let center = points[camp.number - 1]
                let radius = w * 0.043
                let marker = SwiftUI.Path(ellipseIn: CGRect(x: center.x - radius, y: center.y - radius, width: radius * 2, height: radius * 2))
                let current = camp.number == progress.currentCamp && !progress.reachedSummit
                context.fill(marker, with: .color(camp.reached ? Palette.gold : current ? Palette.action(for: path) : Palette.card))
                context.stroke(marker, with: .color(current ? Palette.action(for: path) : Palette.roadCurb), lineWidth: 1)
                let label = camp.isSummit ? "★" : String(camp.number)
                // Decorative labels are fixed in the artwork only. The full
                // accessible map list below exposes all names and statuses.
                var resolved = context.resolve(Text(label).font(.caption2.weight(.bold)))
                resolved.shading = .color(current ? Palette.onAction : Palette.ink)
                context.draw(resolved, at: center)
            }
        }
        // Decorative artwork: its labels must fit their markers at every text size.
        // The accessible camp list below carries the same information and scales.
        .dynamicTypeSize(.large)
    }
}

/// Static Canvas artwork and a single moving mascot.
private struct TrailScene: View {
    let progress: PathProgress
    let path: Path
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    var body: some View {
        Canvas { context, size in
            drawScene(context, size: size)
        }
        .overlay {
            GeometryReader { geometry in
                pip(in: geometry.size)
            }
        }
    }

    private func pip(in size: CGSize) -> some View {
        let steps = progress.trailSteps
        let next = min(progress.completedCount + 1, 60)
        let index = steps.firstIndex(of: next) ?? 0
        let depth = CGFloat(index) / CGFloat(max(steps.count - 1, 1))
        let x = size.width * (0.50 + 0.13 * sin(depth * .pi * 1.4))
        let markerY = size.height * (0.90 - 0.70 * depth)
        let glyphSize = size.width * 0.12 * CGFloat(progress.pipScale)
        return BrandGlyph(kind: .spark, size: glyphSize)
            .position(x: x, y: max(glyphSize / 2, markerY - glyphSize * 0.48))
            .animation(reduceMotion ? nil : Motion.celebrate, value: progress.completedCount)
            .allowsHitTesting(false)
    }

    private func drawScene(_ context: GraphicsContext, size: CGSize) {
        let w = size.width, h = size.height
        let bounds = CGRect(origin: .zero, size: size)
        context.fill(SwiftUI.Path(bounds), with: .linearGradient(
            Gradient(colors: [Palette.skyTop, Palette.skyBottom]), startPoint: .zero,
            endPoint: CGPoint(x: 0, y: h)))
        let sunRadius = w * 0.075
        context.fill(SwiftUI.Path(ellipseIn: CGRect(x: w * 0.80 - sunRadius, y: h * 0.16 - sunRadius,
                                                   width: sunRadius * 2, height: sunRadius * 2)), with: .color(Palette.sun))
        func ridge(_ coordinates: [(CGFloat, CGFloat)], color: Color) {
            var shape = SwiftUI.Path()
            shape.move(to: CGPoint(x: 0, y: h))
            for (x, y) in coordinates { shape.addLine(to: CGPoint(x: w * x, y: h * y)) }
            shape.addLine(to: CGPoint(x: w, y: h))
            shape.closeSubpath()
            context.fill(shape, with: .color(color))
        }
        ridge([(0,0.48),(0.22,0.24),(0.39,0.47),(0.62,0.12),(0.83,0.46),(1,0.33)], color: Palette.ridgeFar)
        ridge([(0,0.64),(0.18,0.40),(0.39,0.65),(0.69,0.38),(1,0.62)], color: Palette.ridgeNear)
        ridge([(0,0.77),(0.23,0.56),(0.52,0.72),(0.81,0.55),(1,0.70)], color: Palette.slope)

        // Perspective road: wider near the viewer, narrowing towards the summit.
        func center(_ depth: CGFloat) -> CGFloat {
            w * (0.50 + 0.13 * sin(depth * .pi * 1.4))
        }
        func y(_ depth: CGFloat) -> CGFloat { h * (0.90 - 0.70 * depth) }
        func halfWidth(_ depth: CGFloat) -> CGFloat { w * (0.22 * (1 - depth) + 0.022) }
        var road = SwiftUI.Path()
        // Start below the frame so the road runs off the bottom edge and the
        // nearest stop sits on the road instead of on its cut-off end.
        for i in -4...24 {
            let d = CGFloat(i) / 24
            let point = CGPoint(x: center(d) - halfWidth(d), y: y(d))
            if i == -4 { road.move(to: point) } else { road.addLine(to: point) }
        }
        for i in (-4...24).reversed() {
            let d = CGFloat(i) / 24
            road.addLine(to: CGPoint(x: center(d) + halfWidth(d), y: y(d)))
        }
        road.closeSubpath()
        context.fill(road, with: .linearGradient(Gradient(colors: [Palette.cardMuted, Palette.card]),
                     startPoint: CGPoint(x: 0, y: h * 0.2), endPoint: CGPoint(x: 0, y: h)))
        context.stroke(road, with: .color(Palette.roadCurb), lineWidth: 1)

        let steps = progress.trailSteps
        let next = min(progress.completedCount + 1, 60)
        // Paint far to near, preserving the spatial order of the stops.
        for (index, step) in Array(steps.enumerated()).reversed() {
            let depth = CGFloat(index) / CGFloat(max(steps.count - 1, 1))
            let point = CGPoint(x: center(depth), y: y(depth))
            let radius = w * (0.050 - 0.027 * depth)
            let done = step <= progress.completedCount
            let current = step == next
            let marker = CGRect(x: point.x - radius, y: point.y - radius * 0.40,
                                width: radius * 2, height: radius * 0.80)
            context.fill(SwiftUI.Path(ellipseIn: marker), with: .color(done ? Palette.fill(for: path) : current ? Palette.gold : Palette.hairline))
            if done {
                var check = SwiftUI.Path()
                check.move(to: CGPoint(x: point.x - radius * 0.4, y: point.y))
                check.addLine(to: CGPoint(x: point.x - radius * 0.1, y: point.y + radius * 0.18))
                check.addLine(to: CGPoint(x: point.x + radius * 0.4, y: point.y - radius * 0.18))
                context.stroke(check, with: .color(Palette.onAction), style: StrokeStyle(lineWidth: max(1, radius * 0.12), lineCap: .round, lineJoin: .round))
            }
        }
        // Permanent summit marker at the horizon.
        var flag = SwiftUI.Path()
        let x = w * 0.62, top = h * 0.05, bottom = h * 0.15
        flag.move(to: CGPoint(x: x, y: bottom))
        flag.addLine(to: CGPoint(x: x, y: top))
        flag.addLine(to: CGPoint(x: x + w * 0.06, y: top + h * 0.02))
        flag.addLine(to: CGPoint(x: x, y: top + h * 0.04))
        context.stroke(flag, with: .color(Palette.goldText), style: StrokeStyle(lineWidth: 2, lineCap: .round, lineJoin: .round))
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
