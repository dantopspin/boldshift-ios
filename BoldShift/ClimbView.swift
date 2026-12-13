import SwiftUI

struct ClimbView: View {
    let model: AppModel
    let profile: Profile
    private enum ViewMode: String, CaseIterable { case trail = "Trail", map = "Map" }
    @State private var mode: ViewMode = .trail
    private var progress: PathProgress { profile.progress(for: profile.selectedPath) }

    var body: some View {
        TimelineView(.periodic(from: .now, by: 60)) { context in
            ScrollView {
                VStack(alignment: .leading, spacing: Metrics.large) {
                    Text(profile.selectedPath.title).font(Typography.display)
                    Text("\(progress.completedCount) of 60 steps completed")
                        .font(Typography.body)
                    Picker("Journey view", selection: $mode) {
                        ForEach(ViewMode.allCases, id: \.self) { value in
                            Text(value.rawValue).tag(value)
                        }
                    }
                    .pickerStyle(.segmented)
                    if mode == .trail {
                        TrailPreview(completed: progress.completedCount, path: profile.selectedPath)
                    } else {
                        JourneyMap(model: model, profile: profile)
                            .id(profile.selectedPath)
                    }
                    if let today = model.day(for: profile, date: context.date) {
                        challengeSection(today: today)
                    } else {
                        Text("The daily boundary is unavailable. Your progress is safe.")
                    }
                }
                .padding(Metrics.pageInset)
            }
        }
        .foregroundStyle(Palette.ink)
        .background(Palette.ground.ignoresSafeArea())
        .disabled(model.busy)
    }

    @ViewBuilder private func challengeSection(today: Int) -> some View {
        if progress.reachedSummit {
            Text("You reached the summit.").font(Typography.title)
        } else if let last = progress.completions.last, today <= last.dayOrdinal {
            Text("Your step is complete.").font(Typography.title)
            if today == last.dayOrdinal {
                Text("How challenging was it?").font(Typography.body)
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
        } else if progress.completedCount >= 7 {
            // Internal development boundary; StoreKit is deliberately not simulated.
            Text("Your free steps are complete.").font(Typography.title)
            Text("You can keep practicing and review your progress.")
        } else if let challenge = model.next(for: profile) {
            VStack(alignment: .leading, spacing: Metrics.medium) {
                Text("Step \(challenge.day)").font(Typography.caption)
                Text(challenge.title).font(Typography.title)
                if let attempt = progress.attempt, attempt.challengeID == challenge.id, attempt.dayOrdinal == today {
                    Text(attempt.variant == .gentle ? challenge.gentle ?? challenge.description :
                            attempt.variant == .alternative ? challenge.alternative ?? challenge.description : challenge.description)
                    Text("Only practice in a safe, appropriate setting. You can stop at any time.")
                        .font(Typography.caption).foregroundStyle(Palette.inkSecondary)
                    PrimaryButton(title: "I did it", path: profile.selectedPath) {
                        Task { await model.complete(challenge) }
                    }
                    Button("Not now") { Task { await model.deferAttempt(path: profile.selectedPath) } }
                        .frame(minHeight: Metrics.minTapTarget)
                } else {
                    Text(challenge.description).font(Typography.body)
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

private struct TrailPreview: View {
    let completed: Int
    let path: Path
    var body: some View {
        Canvas { context, size in
            let w = size.width, h = size.height
            func ridge(_ points: [CGPoint], color: Color) {
                var shape = SwiftUI.Path()
                shape.move(to: CGPoint(x: 0, y: h))
                for point in points { shape.addLine(to: point) }
                shape.addLine(to: CGPoint(x: w, y: h))
                shape.closeSubpath()
                context.fill(shape, with: .color(color))
            }
            ridge([CGPoint(x: 0, y: h * 0.60), CGPoint(x: w * 0.60, y: h * 0.12), CGPoint(x: w, y: h * 0.62)], color: Palette.ridgeFar)
            ridge([CGPoint(x: 0, y: h * 0.75), CGPoint(x: w * 0.22, y: h * 0.36), CGPoint(x: w * 0.55, y: h * 0.75), CGPoint(x: w, y: h * 0.42)], color: Palette.ridgeNear)
            var trail = SwiftUI.Path()
            trail.move(to: CGPoint(x: w * 0.2, y: h))
            trail.addLine(to: CGPoint(x: w * 0.8, y: h))
            trail.addLine(to: CGPoint(x: w * 0.61, y: h * 0.18))
            trail.addLine(to: CGPoint(x: w * 0.59, y: h * 0.18))
            trail.closeSubpath()
            context.fill(trail, with: .color(Palette.card))
            let center = CGPoint(x: w * 0.5, y: h * 0.76)
            let radius = CGFloat(14 + min(completed, 60) / 6)
            context.fill(SwiftUI.Path(ellipseIn: CGRect(x: center.x - radius, y: center.y - radius, width: radius * 2, height: radius * 2)), with: .color(Palette.gold))
        }
        .aspectRatio(1.7, contentMode: .fit)
        .background(Palette.skyTop, in: RoundedRectangle(cornerRadius: Metrics.cardRadius))
        .clipShape(RoundedRectangle(cornerRadius: Metrics.cardRadius))
        .accessibilityHidden(true)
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
                            Image(systemName: camp.reached ? "checkmark.circle.fill" : camp.isSummit ? "flag" : "tent")
                                .accessibilityHidden(true)
                            VStack(alignment: .leading, spacing: Metrics.small) {
                                Text(camp.isSummit ? "Summit" : "Camp \(camp.number)")
                                    .font(Typography.cardTitle)
                                Text(model.curriculum?.campName(path: profile.selectedPath, number: camp.number) ?? "Steps \(camp.firstStep)–\(camp.lastStep)")
                                    .font(Typography.caption)
                                Text(camp.reached ? "Reached" : camp.number == progress.currentCamp ? "Current section" : "Ahead")
                                    .font(Typography.caption)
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
                Text("\(step). \(title)").font(Typography.body)
                Text(done ? "Completed" : current ? "Next step" : "Ahead").font(Typography.caption)
                    .foregroundStyle(Palette.inkSecondary)
            }
            Spacer()
        }
        .accessibilityElement(children: .combine)
    }
}
