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

    @State private var showingStep = false
    @State private var showingSteps = false
    @State private var stepSheetHeight: CGFloat = 0
    /// +1 each time a step is completed on this path; drives the one celebration (DESIGN.md 8.3).
    @State private var celebration = 0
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
            if old.path == new.path && new.count == old.count + 1 { celebration += 1 }
        }
        .sheet(isPresented: $showingPro) { ProView(purchases: model.purchases, path: path) }
        .sheet(isPresented: $showingStep) {
            if let today = model.day(for: profile), let challenge = model.next(for: profile) {
                // The sheet fits its content (DynamicHeightSheet pattern): no dead space
                // under the buttons; it only scrolls when the content is taller than the screen.
                ScrollView {
                    ChallengeCard(model: model, challenge: challenge, progress: progress,
                                  preference: profile.preference, today: today) { showingStep = false }
                        .padding(.horizontal, Metrics.pageInset)
                        .padding(.top, Metrics.large)
                        .padding(.bottom, Metrics.small)
                        .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { stepSheetHeight = $0 }
                }
                .scrollBounceBehavior(.basedOnSize)
                .background(Palette.card)
                .presentationDetents(stepSheetHeight > 0 ? [.height(stepSheetHeight)] : [.large])
                .presentationDragIndicator(.visible)
            }
        }
        .sheet(isPresented: $showingSteps) {
            NavigationStack {
                ScrollView { JourneyMap(model: model, profile: profile).padding(Metrics.pageInset) }
                    .background(Palette.ground)
                    .navigationTitle("All steps")
                    .navigationBarTitleDisplayMode(.inline)
                    .toolbar { ToolbarItem(placement: .confirmationAction) { Button("Done") { showingSteps = false } } }
            }
        }
    }

    private var campNames: [String] {
        (1...8).map { model.curriculum?.campName(path: path, number: $0) ?? "" }
    }

    private func screen(today: Int?) -> some View {
        ZStack(alignment: .top) {
            Palette.skyTop.ignoresSafeArea()
            VStack(spacing: 0) {
                Spacer(minLength: 0)
                // Keep the artwork's own proportions; it sits between the
                // title and the bottom card so the summit and Pip stay visible.
                JourneyCamera(progress: progress, path: path, today: today, overview: mode == .map, campNames: campNames,
                              celebration: celebration)
                    .aspectRatio(mode == .map ? Metrics.mapAspect : Metrics.trailAspect, contentMode: .fit)
            }
            .padding(.top, Metrics.sceneTop)
            ScreenTitle(LocalizedStringKey(path.title), subtitle: subtitle) { viewToggle }
                .padding(.horizontal, Metrics.pageInset)
                .padding(.top, Metrics.small)
        }
        .safeAreaInset(edge: .bottom, spacing: 0) {
            bottomPanel(today: today)
                .animation(reduceMotion ? Motion.crossFade : Motion.celebrate, value: celebration)
                .padding(.horizontal, Metrics.pageInset)
                .padding(.bottom, Metrics.medium)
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
                }
                .buttonStyle(.plain)
                .accessibilityLabel(value == .trail ? "Trail view" : "Map view")
                .accessibilityAddTraits(on ? .isSelected : [])
            }
        }
        .padding(3)
        .background(Palette.card.opacity(0.94), in: Capsule())
        .shadow(color: Palette.ink.opacity(0.08), radius: 5, y: 2)
    }

    @ViewBuilder private func bottomPanel(today: Int?) -> some View {
        if let today {
            if mode == .map {
                BarCard {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("\(progress.camps.filter { $0.reached && !$0.isSummit }.count) of 8 camps").typography(.caption)
                            .textCase(.uppercase).foregroundStyle(Palette.inkSecondary)
                        Text(campName ?? path.title).typography(.cardTitle).lineLimit(1)
                    }
                    Spacer(minLength: 0)
                    BarButton(title: String(localized: "All steps"), path: path) { showingSteps = true }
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
            if progress.completions.last?.dayOrdinal == today { completionCard } else {
                BarCard { Text("You reached the summit. Keep practising whenever you like.").typography(.body) }
            }
        case .clockBehind:
            BarCard { Text("The date is earlier than your last saved step. Your progress is safe.").typography(.body) }
        case .completeToday:
            completionCard
                .transition(reduceMotion ? .opacity : .move(edge: .bottom).combined(with: .opacity))
        case .locked:
            BarCard {
                VStack(alignment: .leading, spacing: 2) {
                    Text("Camp 1 reached").typography(.caption).textCase(.uppercase).foregroundStyle(Palette.goldText)
                    Text("Your free steps are done").typography(.cardTitle).lineLimit(1)
                }
                Spacer(minLength: 0)
                if model.purchases.checked {
                    BarButton(title: String(localized: "See plans"), path: path) { showingPro = true }
                } else {
                    ProgressView()
                }
            }
        case .ready:
            if let challenge = model.next(for: profile) {
                let active = progress.attempt.flatMap { $0.challengeID == challenge.id && $0.dayOrdinal == today ? $0 : nil }
                BarCard {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(active == nil ? "Step \(challenge.day) · Today" : "Step \(challenge.day) · \(active!.variant.title) version")
                            .typography(.caption).textCase(.uppercase).foregroundStyle(Palette.inkSecondary)
                        Text(challenge.title).typography(.cardTitle).lineLimit(1).minimumScaleFactor(0.85)
                        Button(active == nil ? (challenge.supports(.gentle) ? "Gentle version available" : "See details") : "Change or stop") {
                            showingStep = true
                        }
                        .typography(.caption)
                        .foregroundStyle(Palette.action(for: path))
                        .underline()
                        .frame(minHeight: Metrics.minTapTarget - 14, alignment: .leading)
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
                Text(progress.reachedSummit ? "Summit reached." : "Step \(progress.completedCount), done.")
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
    var onClose: () -> Void = {}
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
            Text("Step \(challenge.day) of 60").typography(.caption)
                .textCase(.uppercase)
                .foregroundStyle(Palette.inkSecondary)
            Text(challenge.title).typography(.display).accessibilityAddTraits(.isHeader)
            if let active {
                Text(active.variant.title + " version").typography(.caption)
                Text(challenge.text(for: active.variant) ?? challenge.description).typography(.body)
                Text("Only practice in a safe, appropriate setting. Stop whenever you need to.")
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
                Text(challenge.text(for: selection) ?? challenge.description).typography(.body)
                    .id(selection)
                    .transition(.opacity)
                if available.count > 1 {
                    Eyebrow("Choose your version")
                    VStack(spacing: Metrics.small) {
                        ForEach(available, id: \.self) { variant in
                            VersionOption(variant: variant, path: challenge.path, selected: variant == selection,
                                          suggested: variant == recommended) {
                                withAnimation(reduceMotion ? nil : Motion.snappy) { chosen = variant }
                            }
                        }
                    }
                }
                Text("Only practise in a safe, appropriate setting. You can stop at any time.")
                    .typography(.caption).foregroundStyle(Palette.inkSecondary)
                PrimaryButton(title: String(localized: "Start step"), path: challenge.path) {
                    let variant = selection
                    Task { await model.begin(challenge, variant: variant) }
                    onClose()
                }
                Button("Not today") { onClose() }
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
    let selected: Bool
    let suggested: Bool
    let action: () -> Void

    private var detail: String {
        switch variant {
        case .standard: String(localized: "The full step")
        case .gentle: String(localized: "A smaller, softer version")
        case .alternative: String(localized: "Practise privately first")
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
                        Text(variant.title).typography(.body).fontWeight(.heavy)
                        if suggested {
                            Text("Suggested").typography(.caption)
                                .foregroundStyle(Palette.goldText)
                                .padding(.horizontal, 7).padding(.vertical, 2)
                                .background(Palette.goldTint, in: Capsule())
                        }
                    }
                    Text(detail).typography(.caption).foregroundStyle(Palette.inkSecondary)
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
    var celebration = 0
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        ZStack {
            TrailScene(progress: progress, path: path, celebration: celebration)
                .scaleEffect(overview && !reduceMotion ? Metrics.cameraFarScale : 1)
                .opacity(overview ? 0 : 1)
            CampOverview(progress: progress, path: path, names: campNames)
                .scaleEffect(!overview && !reduceMotion ? Metrics.cameraNearScale : 1)
                .opacity(overview ? 1 : 0)
        }
        .animation(reduceMotion ? Motion.crossFade : Motion.camera, value: overview)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(overview ? "Map of eight camps and the summit" : "Trail")
        .accessibilityValue(progress.reachedSummit ? "Summit reached"
            : "Step \(progress.completedCount + 1) of 60. \(progress.camps.filter { $0.reached && !$0.isSummit }.count) of 8 camps reached. \(pipMessage)")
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
            BrandGlyph(kind: .spark, size: 34).tag(0)
        }
        .dynamicTypeSize(.large)
    }
}

/// Static Canvas artwork and a single moving mascot.
private struct TrailScene: View {
    let progress: PathProgress
    let path: Path
    var celebration = 0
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
            .keyframeAnimator(initialValue: Hop(), trigger: reduceMotion ? 0 : celebration) { pip, hop in
                pip.scaleEffect(x: hop.stretch, y: 2 - hop.stretch, anchor: .bottom)
                    .offset(y: hop.lift * glyphSize)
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
            .background { SparkBurst(trigger: reduceMotion ? 0 : celebration, size: glyphSize * 2.6) }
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
private struct SparkleShape: Shape {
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
