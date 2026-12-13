import SwiftUI

struct ClimbView: View {
    let model: AppModel
    let profile: Profile
    private enum ViewMode: String, CaseIterable { case trail = "Trail", map = "Map" }
    @State private var mode: ViewMode = .trail
    @State private var showingPro = false
    private var progress: PathProgress { profile.progress(for: profile.selectedPath) }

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
                    if mode == .trail {
                        TrailScene(progress: progress, path: profile.selectedPath)
                    }
                    if let today = model.day(for: profile, date: context.date) {
                        challengeSection(today: today)
                    } else {
                        Text("The daily boundary is unavailable. Your progress is safe.")
                    }
                    if mode == .map {
                        JourneyMap(model: model, profile: profile)
                            .id(profile.selectedPath)
                    }
                }
                .padding(Metrics.pageInset)
            }
        }
        .foregroundStyle(Palette.ink)
        .background(Palette.ground.ignoresSafeArea())
        .disabled(model.busy)
        .sheet(isPresented: $showingPro) { ProView(purchases: model.purchases, path: profile.selectedPath) }
    }

    @ViewBuilder private func challengeSection(today: Int) -> some View {
        if progress.reachedSummit {
            Text("You reached the summit.").typography(.title)
        } else if let last = progress.completions.last, today <= last.dayOrdinal {
            Text("Your step is complete.").typography(.title)
            if today == last.dayOrdinal {
                Text("How challenging was it?").typography(.body)
                ForEach([DifficultyRating.easy, .right, .hard], id: \.self) { rating in
                    Button {
                        Task { await model.rate(path: profile.selectedPath, id: last.challengeID, rating: rating) }
                    } label: {
                        HStack {
                            Text(rating == .easy ? "Too easy" : rating == .right ? "Just right" : "Too hard")
                            Spacer()
                            if last.rating == rating { Image(systemName: "checkmark").accessibilityLabel("Selected") }
                        }
                        .frame(minHeight: Metrics.minTapTarget)
                    }
                }
            }
        } else if progress.completedCount >= 7 && !model.purchases.hasPro {
            Text("Your free steps are complete.").typography(.title)
            Text("You can keep practicing and review your progress.")
            PrimaryButton(title: "Explore Pro", path: profile.selectedPath) { showingPro = true }
        } else if let challenge = model.next(for: profile) {
            VStack(alignment: .leading, spacing: Metrics.medium) {
                Text("Step \(challenge.day)").typography(.caption)
                Text(challenge.title).typography(.title)
                if let attempt = progress.attempt, attempt.challengeID == challenge.id, attempt.dayOrdinal == today {
                    Text(attempt.variant == .gentle ? challenge.gentle ?? challenge.description :
                            attempt.variant == .alternative ? challenge.alternative ?? challenge.description : challenge.description)
                    Text("Only practice in a safe, appropriate setting. You can stop at any time.")
                        .typography(.caption).foregroundStyle(Palette.inkSecondary)
                    PrimaryButton(title: "I did it", path: profile.selectedPath) {
                        Task { await model.complete(challenge) }
                    }
                    Button("Not now") { Task { await model.deferAttempt(path: profile.selectedPath) } }
                        .frame(minHeight: Metrics.minTapTarget)
                } else {
                    Text(challenge.description).typography(.body)
                    let recommended = progress.recommendation(today: today, preference: profile.preference)
                    let chosen: Variant = challenge.supports(recommended) ? recommended : .standard
                    PrimaryButton(title: "Start \(chosen.title.lowercased()) version", path: profile.selectedPath) {
                        Task { await model.begin(challenge, variant: chosen) }
                    }
                    ForEach([Variant.standard, .gentle, .alternative].filter { $0 != chosen && challenge.supports($0) }, id: \.self) { variant in
                        Button("\(variant.title) version") { Task { await model.begin(challenge, variant: variant) } }
                            .frame(minHeight: Metrics.minTapTarget)
                    }
                }
            }
            .padding(Metrics.cardPadding)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(Palette.card, in: RoundedRectangle(cornerRadius: Metrics.cardRadius))
        }
    }
}

/// Lightweight, static Canvas artwork. No timers, motion sensors or animated loops.
/// The accessible summary and actual challenge controls are outside the scene.
private struct TrailScene: View {
    let progress: PathProgress
    let path: Path

    var body: some View {
        VStack(alignment: .leading, spacing: Metrics.small) {
            Canvas { context, size in
                drawScene(context, size: size)
            }
            .aspectRatio(1.22, contentMode: .fit)
            .clipShape(RoundedRectangle(cornerRadius: Metrics.cardRadius))
            .accessibilityHidden(true)
            HStack {
                Label(progress.reachedSummit ? "Summit reached" : "Step \(progress.completedCount + 1) of 60",
                      systemImage: progress.reachedSummit ? "flag.checkered" : "location.fill")
                Spacer()
                Text("\(progress.camps.filter { $0.reached && !$0.isSummit }.count) / 8 camps")
            }
            .typography(.caption)
            .foregroundStyle(Palette.inkSecondary)
            .accessibilityElement(children: .combine)
        }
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
        for i in 0...24 {
            let d = CGFloat(i) / 24
            let point = CGPoint(x: center(d) - halfWidth(d), y: y(d))
            if i == 0 { road.move(to: point) } else { road.addLine(to: point) }
        }
        for i in (0...24).reversed() {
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
                context.stroke(check, with: .color(Palette.ink), style: StrokeStyle(lineWidth: max(1, radius * 0.12), lineCap: .round, lineJoin: .round))
            }
            if current {
                drawPip(context, at: point, size: w * (0.075 + CGFloat(progress.completedCount) / 60 * 0.035))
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

    private func drawPip(_ context: GraphicsContext, at point: CGPoint, size: CGFloat) {
        let x = point.x, y = point.y - size * 0.16
        var spark = SwiftUI.Path()
        spark.move(to: CGPoint(x: x, y: y - size * 1.35))
        spark.addQuadCurve(to: CGPoint(x: x + size * 0.58, y: y - size * 0.42),
                           control: CGPoint(x: x + size * 0.67, y: y - size * 0.95))
        spark.addQuadCurve(to: CGPoint(x: x, y: y), control: CGPoint(x: x + size * 0.52, y: y))
        spark.addQuadCurve(to: CGPoint(x: x - size * 0.58, y: y - size * 0.42),
                           control: CGPoint(x: x - size * 0.52, y: y))
        spark.addQuadCurve(to: CGPoint(x: x, y: y - size * 1.35),
                           control: CGPoint(x: x - size * 0.67, y: y - size * 0.95))
        spark.closeSubpath()
        context.fill(spark, with: .linearGradient(Gradient(colors: [Palette.pipLight, Palette.pipMid, Palette.pipShade]),
                  startPoint: CGPoint(x: x + size * 0.5, y: y - size), endPoint: CGPoint(x: x - size * 0.5, y: y)))
        for offset in [-0.20, 0.20] as [CGFloat] {
            let eye = CGRect(x: x + size * offset - size * 0.045, y: y - size * 0.49,
                             width: size * 0.09, height: size * 0.12)
            context.fill(SwiftUI.Path(ellipseIn: eye), with: .color(Palette.onGold))
        }
    }
}

private struct JourneyMap: View {
    let model: AppModel
    let profile: Profile
    @State private var expanded: Int?
    private var progress: PathProgress { profile.progress(for: profile.selectedPath) }
    private var openCamp: Int { expanded ?? progress.currentCamp }

    var body: some View {
        VStack(alignment: .leading, spacing: Metrics.medium) {
            ForEach(progress.camps) { camp in
                VStack(alignment: .leading, spacing: Metrics.small) {
                    Button {
                        expanded = openCamp == camp.number ? 0 : camp.number
                    } label: {
                        HStack {
                            BrandGlyph(kind: camp.isSummit ? .summit : .camp)
                            VStack(alignment: .leading, spacing: Metrics.small) {
                                Text(camp.isSummit ? "Summit" : "Camp \(camp.number)")
                                    .typography(.cardTitle)
                                Text(model.curriculum?.campName(path: profile.selectedPath, number: camp.number) ?? "Steps \(camp.firstStep)–\(camp.lastStep)")
                                    .typography(.caption)
                                Text(camp.reached ? "Reached" : camp.number == progress.currentCamp ? "Current section" : "Ahead")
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
        let title = model.curriculum?.ordered(profile.selectedPath).first(where: { $0.day == step })?.title ?? "Step \(step)"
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
