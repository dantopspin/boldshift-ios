import SwiftUI

extension Nerves {
    /// On the four buttons, under "How nervous are you?".
    var short: LocalizedStringKey {
        switch self {
        case .calm: "Calm"
        case .little: "A little"
        case .quite: "Quite"
        case .very: "Very"
        }
    }
    var long: String {
        switch self {
        case .calm: String(localized: "Calm")
        case .little: String(localized: "A little nervous")
        case .quite: String(localized: "Quite nervous")
        case .very: String(localized: "Very nervous")
        }
    }
}

extension BraveMoment.Kind {
    var title: String {
        switch self {
        case .spokeUp: String(localized: "Spoke up")
        case .saidNo: String(localized: "Said no")
        case .askedForHelp: String(localized: "Asked for help")
        case .startedChat: String(localized: "Started a chat")
        }
    }
}
extension BraveMoment {
    var title: String { text.isEmpty ? kind?.title ?? "" : text }
}

/// "3 days in a row", from the second day. After a gap it simply isn't there: nothing says it ended.
func daysInARowText(_ days: Int) -> String? {
    days >= 2 ? String(localized: "\(days) days in a row") : nil
}

// MARK: - Before and after (boards 54–57)

/// Four words from calm to very nervous. Tapping the chosen one clears it: the question is optional.
struct NervesScale: View {
    @Binding var selection: Nerves?
    /// Marked under its button on the way back.
    var guess: Nerves?
    let path: Path
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        let layout = dynamicTypeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(spacing: Space.close))
            : AnyLayout(HStackLayout(alignment: .top, spacing: Space.close))
        layout {
            ForEach(Nerves.allCases, id: \.self) { value in
                let on = selection == value
                Button {
                    withAnimation(Motion.choose(reduceMotion)) { selection = on ? nil : value }
                } label: {
                    VStack(spacing: Space.tight) {
                        Text(value.short).typography(.label)
                            .foregroundStyle(on ? Palette.accent(for: path) : Palette.ink)
                            .lineLimit(1).minimumScaleFactor(0.8)
                            .frame(maxWidth: .infinity, minHeight: Metrics.primaryHeight)
                            .choiceSurface(on, path: path)
                        if guess == value {
                            Text("Your guess").typography(.caption).foregroundStyle(Palette.goldText)
                        }
                    }
                    .contentShape(Rectangle())
                }
                .buttonStyle(PressableButtonStyle())
                .accessibilityAddTraits(on ? .isSelected : [])
                .accessibilityIdentifier("nerves.\(value.rawValue)")
            }
        }
        .haptic(.choose, trigger: selection)
        .sound(.choose, trigger: selection) { _, new in new != nil }
    }
}

/// "Your guess: quite nervous. Really: a little nervous."
struct NervesComparison: View {
    let guess: Nerves
    let felt: Nerves
    let path: Path

    var body: some View {
        VStack(alignment: .leading, spacing: Space.close) {
            row("Your guess", guess.long, Palette.ink)
            row("Really", felt.long, Palette.accent(for: path))
        }
    }
    private func row(_ title: LocalizedStringKey, _ value: String, _ color: Color) -> some View {
        ViewThatFits(in: .horizontal) {
            HStack(alignment: .firstTextBaseline, spacing: Space.beside) {
                Text(title).typography(.caption).foregroundStyle(Palette.inkSecondary).frame(width: 84, alignment: .leading)
                Text(value).typography(.label).foregroundStyle(color)
                Spacer(minLength: 0)
            }
            .lineLimit(1)
            VStack(alignment: .leading, spacing: Space.tight) {
                Text(title).typography(.caption).foregroundStyle(Palette.inkSecondary)
                Text(value).typography(.label).foregroundStyle(color)
            }
        }
        .accessibilityElement(children: .combine)
    }
}

/// Growth: the last seven guesses against how the steps really went.
struct NervesCard: View {
    let checks: [NerveCheck]
    let path: Path
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    private var recent: [NerveCheck] { Array(checks.suffix(7).reversed()) }

    /// Says only what the numbers say. With none better, the courage is what counts.
    private var headline: String {
        let better = recent.count { $0.outcome == .better }
        if recent.count == 1 {
            return switch recent[0].outcome {
            case .better: String(localized: "Your last step went better than you expected.")
            case .asGuessed: String(localized: "It felt just as you guessed, and you did it.")
            case .harder: String(localized: "It was harder than you guessed, and you did it.")
            }
        }
        return better == 0 ? String(localized: "Your last \(recent.count) steps: you did them all, however they felt.")
            : String(localized: "\(better) of your last \(recent.count) steps went better than you expected.")
    }

    var body: some View {
        VStack(alignment: .leading, spacing: Space.peer) {
            VStack(alignment: .leading, spacing: Space.close) {
                Eyebrow("Your guess and how it went")
                Text(headline).typography(.cardTitle).fixedSize(horizontal: false, vertical: true)
                    .accessibilityIdentifier("growth.nerves.headline")
            }
            if dynamicTypeSize.isAccessibilitySize {
                VStack(alignment: .leading, spacing: Space.peer) {
                    ForEach(recent) { check in
                        VStack(alignment: .leading, spacing: Space.close) {
                            Text("Step \(check.step)").typography(.label)
                            NervesComparison(guess: check.guess, felt: check.felt, path: path)
                        }
                    }
                }
            } else {
                chart
            }
        }
        .padding(Inset.card)
        .frame(maxWidth: .infinity, alignment: .leading)
        .cardSurface()
    }

    private var chart: some View {
        VStack(alignment: .leading, spacing: Space.beside) {
            HStack {
                Text("Calm")
                Spacer()
                Text("Very nervous")
            }
            .typography(.caption).foregroundStyle(Palette.inkSecondary)
            .padding(.leading, Self.labelWidth + Space.beside)
            .accessibilityElement(children: .combine)
            ForEach(recent) { check in
                HStack(spacing: Space.beside) {
                    Text("Step \(check.step)").typography(.caption).foregroundStyle(Palette.inkSecondary)
                        .lineLimit(1).minimumScaleFactor(0.8)
                        .frame(width: Self.labelWidth, alignment: .leading)
                    line(check)
                }
                .accessibilityElement(children: .ignore)
                // Something to read, not to tap.
                .accessibilityAddTraits(.isStaticText)
                .accessibilityLabel("Step \(check.step)")
                .accessibilityValue("Your guess: \(check.guess.long). Really: \(check.felt.long).")
            }
            HStack(spacing: Space.peer) {
                HStack(spacing: Space.close) { guessDot; Text("Your guess") }
                HStack(spacing: Space.close) { feltDot; Text("Really") }
            }
            .typography(.caption).foregroundStyle(Palette.inkSecondary)
            .accessibilityElement(children: .combine)
        }
    }

    private static let labelWidth: CGFloat = 52
    private static let dot: CGFloat = 16
    private var guessDot: some View {
        Circle().fill(Palette.card).overlay(Circle().strokeBorder(Palette.inkSecondary, lineWidth: Stroke.selected))
            .frame(width: Self.dot, height: Self.dot)
    }
    private var feltDot: some View {
        Circle().fill(Palette.accent(for: path)).frame(width: 10, height: 10).frame(width: Self.dot, height: Self.dot)
    }

    private func line(_ check: NerveCheck) -> some View {
        GeometryReader { geometry in
            let gap = (geometry.size.width - Self.dot) / CGFloat(Nerves.allCases.count - 1)
            let guess = gap * CGFloat(check.guess.rawValue), felt = gap * CGFloat(check.felt.rawValue)
            ZStack(alignment: .leading) {
                Capsule().fill(Palette.cardMuted).frame(height: Stroke.selected)
                Capsule().fill(check.outcome == .harder ? Palette.goldLine : Palette.fill(for: path).opacity(0.45))
                    .frame(width: abs(guess - felt), height: 4)
                    .offset(x: min(guess, felt) + Self.dot / 2)
                guessDot.offset(x: guess)
                feltDot.offset(x: felt)
            }
            .frame(maxHeight: .infinity)
        }
        .frame(height: Self.dot)
    }
}

// MARK: - Brave moments (boards 58, 59)

/// Courage nobody planned: pick what it was, write a line, or both.
struct BraveMomentSheet: View {
    let model: AppModel
    let path: Path
    @State private var height: CGFloat = 0
    @State private var kind: BraveMoment.Kind?
    @State private var text = ""
    @State private var saving = false
    @FocusState private var writing: Bool
    @Environment(\.dismiss) private var dismiss
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(ToastCenter.self) private var toasts

    private var clean: String { text.trimmingCharacters(in: .whitespacesAndNewlines) }
    private var tooLong: Bool { clean.utf8.count > BraveMoment.maximumBytes }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: Space.section) {
                VStack(alignment: .leading, spacing: Space.beside) {
                    PipView(size: PipSize.medium, mood: .celebrating)
                    VStack(alignment: .leading, spacing: Space.close) {
                        Text("What did you do?").typography(.display).accessibilityAddTraits(.isHeader)
                        Text("Big or small, planned or not. If it took nerve, it counts.")
                            .typography(.body).foregroundStyle(Palette.inkSecondary)
                    }
                    .fixedSize(horizontal: false, vertical: true)
                }
                VStack(alignment: .leading, spacing: Space.beside) {
                    let columns = Array(repeating: GridItem(.flexible(), spacing: Space.beside),
                                        count: dynamicTypeSize.isAccessibilitySize ? 1 : 2)
                    LazyVGrid(columns: columns, spacing: Space.beside) {
                        ForEach(BraveMoment.Kind.allCases, id: \.self) { option($0) }
                    }
                    .haptic(.choose, trigger: kind)
                    TextField("Or in your own words", text: $text, axis: .vertical)
                        .typography(.body).lineLimit(2...4)
                        .focused($writing).submitLabel(.done)
                        .onChange(of: text) { _, new in
                            if new.hasSuffix("\n") { text = String(new.dropLast()); writing = false }
                        }
                        .padding(Inset.row)
                        .background(Palette.card, in: RoundedRectangle(cornerRadius: Metrics.optionRadius))
                        .overlay(RoundedRectangle(cornerRadius: Metrics.optionRadius).strokeBorder(Palette.hairline, lineWidth: Stroke.outline))
                        .accessibilityIdentifier("moment.text")
                    if tooLong {
                        Text("That's a little too long. Shorten it to keep it.")
                            .typography(.caption).foregroundStyle(Palette.emberText)
                    }
                }
                VStack(spacing: Space.close) {
                    Button(saving ? "Saving…" : "Keep it", action: keep)
                        .buttonStyle(PrimaryFillStyle(path: path))
                        .disabled(saving || tooLong || (kind == nil && clean.isEmpty))
                    Button("Not now") { dismiss() }
                        .typography(.button).foregroundStyle(Palette.inkSecondary)
                        .frame(maxWidth: .infinity, minHeight: Metrics.minTapTarget)
                        .disabled(saving)
                }
            }
            .padding(.horizontal, Inset.page)
            .padding(.top, Space.section)
            .padding(.bottom, Space.beside)
            .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { height = $0 }
        }
        .scrollBounceBehavior(.basedOnSize)
        .scrollDismissesKeyboard(.interactively)
        .foregroundStyle(Palette.ink)
        .background(Palette.card.ignoresSafeArea())
        .floatingSheetStyle()
        .presentationDetents(dynamicTypeSize.isAccessibilitySize || height <= 0 ? [.large] : [.height(height)])
        .presentationDragIndicator(.visible)
        .interactiveDismissDisabled(saving || !clean.isEmpty)
    }

    private func option(_ value: BraveMoment.Kind) -> some View {
        let on = kind == value
        return Button {
            withAnimation(Motion.choose(reduceMotion)) { kind = on ? nil : value }
        } label: {
            Text(value.title).typography(.label)
                .foregroundStyle(on ? Palette.accent(for: path) : Palette.ink)
                .multilineTextAlignment(.center)
                .padding(.horizontal, Inset.row)
                .frame(maxWidth: .infinity, minHeight: Metrics.primaryHeight)
                .choiceSurface(on, path: path)
        }
        .buttonStyle(PressableButtonStyle())
        .accessibilityAddTraits(on ? .isSelected : [])
    }

    private func keep() {
        guard !saving else { return }
        saving = true
        writing = false
        Task {
            let kept = await model.addBraveMoment(path: path, kind: kind, text: clean)
            saving = false
            // Not saved: the words stay here, and the app's own message says what happened.
            guard kept else { return }
            toasts.show(String(localized: "Kept. Pip is a little brighter."))
            dismiss()
        }
    }
}

struct BraveMomentRow: View {
    let title: String
    let detail: String
    var body: some View {
        HStack(spacing: Space.beside) {
            SparkTile()
            VStack(alignment: .leading, spacing: Space.tight) {
                Text(title).typography(.label).foregroundStyle(Palette.ink).multilineTextAlignment(.leading)
                Text(detail).typography(.caption).foregroundStyle(Palette.inkSecondary)
            }
            .fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 0)
        }
        .accessibilityElement(children: .combine)
    }
}

struct SparkTile: View {
    var body: some View {
        SparkleShape().fill(Palette.gold).frame(width: 18, height: 18)
            .frame(width: Metrics.iconTile, height: Metrics.iconTile)
            .background(Palette.goldTint, in: RoundedRectangle(cornerRadius: Metrics.iconTileRadius))
            .accessibilityHidden(true)
    }
}

/// Every brave moment on every path, newest first, each one removable.
struct BraveMomentsView: View {
    let model: AppModel
    @State private var adding = false
    @State private var removing: BraveMoment?
    private var profile: Profile? { if case .ready(let profile) = model.launch { profile } else { nil } }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: Space.peer) {
                ScreenTitle("Brave moments", subtitle: String(localized: "Courage outside your 60 steps · private"))
                if let profile {
                    let moments = Array(profile.braveMoments.reversed())
                    if moments.isEmpty {
                        Text("Nothing here yet. Add one whenever something took nerve.")
                            .typography(.body).foregroundStyle(Palette.inkSecondary)
                    } else {
                        LazyVStack(spacing: 0) {
                            ForEach(moments) { moment in
                                HStack(spacing: Space.close) {
                                    BraveMomentRow(title: moment.title, detail: model.formattedDate(for: profile, day: moment.day) ?? "")
                                    Button { removing = moment } label: {
                                        Image(systemName: "trash").foregroundStyle(Palette.inkSecondary)
                                            .frame(width: Metrics.minTapTarget, height: Metrics.minTapTarget)
                                            .contentShape(Rectangle())
                                    }
                                    .buttonStyle(PressableButtonStyle())
                                    .accessibilityLabel("Remove \(moment.title)")
                                }
                                .padding(.vertical, Space.beside)
                                if moment.id != moments.last?.id { Divider() }
                            }
                        }
                        .padding(.horizontal, Inset.button)
                        .cardSurface()
                    }
                    Button("Add a moment") { adding = true }
                        .buttonStyle(PrimaryFillStyle(path: profile.selectedPath))
                }
            }
            .padding(.horizontal, Inset.page)
            .padding(.bottom, Space.section)
        }
        .navigationTitle("Brave moments")
        .navigationBarTitleDisplayMode(.inline)
        .brandPage()
        .toolbar {
            ToolbarItem(placement: .principal) { Color.clear.frame(width: 1, height: 1).accessibilityHidden(true) }
        }
        .sheet(isPresented: $adding) { BraveMomentSheet(model: model, path: profile?.selectedPath ?? .social).holdClimbRoute(model) }
        .alert("Remove this moment?", isPresented: Binding(get: { removing != nil }, set: { if !$0 { removing = nil } }), presenting: removing) { moment in
            Button("Remove", role: .destructive) { Task { await model.removeBraveMoment(id: moment.id) } }
            Button("Keep it", role: .cancel) {}
        } message: { _ in Text("Its spark goes with it. This can't be undone.") }
    }
}

// MARK: - The trail that remembers (boards 60, 61)

/// A finished step, tapped later: the photo, the words, and how it went against the guess.
struct StepMemoryView: View {
    let model: AppModel
    let path: Path
    let step: Int
    @State private var height: CGFloat = 0
    @State private var editing: ReflectionTarget?
    @Environment(\.dismiss) private var dismiss
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    private var profile: Profile? { if case .ready(let profile) = model.launch { profile } else { nil } }

    var body: some View {
        ScrollView {
            if let profile, let done = profile.progress(for: path).completions[safe: step - 1] {
                content(profile, done)
                    .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { height = $0 }
            }
        }
        .scrollBounceBehavior(.basedOnSize)
        .foregroundStyle(Palette.ink)
        .background(Palette.card.ignoresSafeArea())
        .floatingSheetStyle()
        .presentationDetents(dynamicTypeSize.isAccessibilitySize || height <= 0 ? [.large] : [.height(height)])
        .presentationDragIndicator(.visible)
        .sheet(item: $editing) { ReflectionEditor(model: model, target: $0).holdClimbRoute(model) }
    }

    private func content(_ profile: Profile, _ done: Completion) -> some View {
        let date = model.formattedDate(for: profile, day: done.dayOrdinal) ?? ""
        return VStack(alignment: .leading, spacing: Space.section) {
            VStack(alignment: .leading, spacing: Space.close) {
                Text("Step \(step) · \(date)").typography(.caption).textCase(.uppercase).tracking(0.5)
                    .foregroundStyle(Palette.goldText)
                Text(model.curriculum?.exercise(path: path, id: done.challengeID)?.title ?? "")
                    .typography(.display).accessibilityAddTraits(.isHeader)
            }
            .fixedSize(horizontal: false, vertical: true)
            VStack(alignment: .leading, spacing: Space.beside) {
                SavedPhotoPreview(model: model, path: path, challengeID: done.challengeID, pixels: 1200) { photo, finished in
                    Color.clear.frame(height: 200)
                        .overlay {
                            if let photo {
                                Image(uiImage: photo).resizable().scaledToFill()
                                    .accessibilityLabel("Your photo from this step")
                            } else { PhotoPreviewPlaceholder(finished: finished) }
                        }
                        .clipShape(RoundedRectangle(cornerRadius: Metrics.chipCardRadius))
                }
                if let note = done.reflection {
                    Text("\u{201C}\(note)\u{201D}").typography(.label).foregroundStyle(Palette.goldText)
                        .fixedSize(horizontal: false, vertical: true)
                        .padding(Inset.button)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .background(Palette.goldTint, in: RoundedRectangle(cornerRadius: Metrics.chipCardRadius))
                } else {
                    Text("You did this one. Add a line about it whenever you like.")
                        .typography(.body).foregroundStyle(Palette.inkSecondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
                if let guess = done.expected, let felt = done.felt {
                    NervesComparison(guess: guess, felt: felt, path: path).padding(.top, Space.close)
                }
            }
            VStack(spacing: Space.close) {
                Button("Done") { dismiss() }.buttonStyle(PrimaryFillStyle(path: path))
                Button(done.reflection == nil ? "Add a note" : "Edit note") { editing = ReflectionTarget(path: path, completion: done) }
                    .typography(.button).foregroundStyle(Palette.inkSecondary)
                    .frame(maxWidth: .infinity, minHeight: Metrics.minTapTarget)
            }
        }
        .padding(.horizontal, Inset.page)
        .padding(.top, Space.section)
        .padding(.bottom, Space.beside)
    }
}

/// A gold pennant with a notch, the shape of the flags on the trail.
struct PennantShape: Shape {
    func path(in rect: CGRect) -> SwiftUI.Path {
        var path = SwiftUI.Path()
        path.move(to: rect.origin)
        path.addLine(to: CGPoint(x: rect.maxX, y: rect.minY))
        path.addLine(to: CGPoint(x: rect.maxX - rect.width * 0.13, y: rect.midY))
        path.addLine(to: CGPoint(x: rect.maxX, y: rect.maxY))
        path.addLine(to: CGPoint(x: rect.minX, y: rect.maxY))
        path.closeSubpath()
        return path
    }
}

/// A camp's flag, in someone's own words. Offered once on reaching the camp when there's a note
/// to take them from, and from the camp's guide at any time after.
struct CampFlagView: View {
    let model: AppModel
    let path: Path
    let camp: Int
    @State private var words = ""
    @State private var choosing = false
    @State private var confirmingRemoval = false
    @State private var saving = false
    @FocusState private var writing: Bool
    @Environment(\.dismiss) private var dismiss
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(ToastCenter.self) private var toasts

    private var profile: Profile? { if case .ready(let profile) = model.launch { profile } else { nil } }
    private var suggestions: [String] { CampFlag.suggestions(from: profile?.campNotes(path: path, camp: camp) ?? []) }
    private var clean: String { words.trimmingCharacters(in: .whitespacesAndNewlines) }
    private var existingFlag: Bool { profile?.campFlag(path: path, camp: camp) != nil }

    var body: some View {
        VStack(spacing: 0) {
            ScrollView {
                VStack(spacing: Space.peer) {
                    flag.padding(.top, Space.hero)
                    VStack(spacing: Space.close) {
                        Text("Your Camp \(camp) flag").typography(.display).accessibilityAddTraits(.isHeader)
                        Text(suggestions.contains(clean) ? "Made from your own words. It stays with this camp."
                             : "A few words you'd like to remember it by. It stays with this camp.")
                            .typography(.body).foregroundStyle(Palette.inkSecondary)
                    }
                    .multilineTextAlignment(.center).fixedSize(horizontal: false, vertical: true)
                    if choosing { choices.transition(.opacity) }
                }
                .padding(.horizontal, Inset.page)
                .padding(.bottom, Space.peer)
                .frame(maxWidth: .infinity)
            }
            .scrollBounceBehavior(.basedOnSize)
            .scrollDismissesKeyboard(.interactively)
            if !writing {
                VStack(spacing: Space.close) {
                    Button(saving ? "Saving…" : (existingFlag ? "Save words" : "Plant it"), action: plant)
                        .buttonStyle(PrimaryFillStyle(path: path))
                        .disabled(saving || clean.isEmpty || clean.utf8.count > 512)
                    if existingFlag {
                        Button("Remove flag", role: .destructive) { confirmingRemoval = true }
                            .typography(.button).foregroundStyle(Palette.destructiveText)
                            .frame(minHeight: Metrics.minTapTarget).disabled(saving)
                    }
                    HStack {
                        if !choosing {
                            Button("Choose other words") { withAnimation(Motion.change(reduceMotion)) { choosing = true } }
                                .frame(maxWidth: .infinity, minHeight: Metrics.minTapTarget)
                        }
                        Button("Not now") { dismiss() }
                            .frame(maxWidth: .infinity, minHeight: Metrics.minTapTarget)
                    }
                    .typography(.button).foregroundStyle(Palette.inkSecondary).disabled(saving)
                }
                .padding(.horizontal, Inset.page)
                .padding(.bottom, Space.close)
            }
        }
        .foregroundStyle(Palette.ink)
        .background(LinearGradient(colors: [Palette.skyTop, Palette.goldTint], startPoint: .top, endPoint: .bottom).ignoresSafeArea())
        .presentationDragIndicator(.visible)
        .interactiveDismissDisabled(saving || confirmingRemoval)
        .alert("Remove this flag?", isPresented: $confirmingRemoval) {
            Button("Remove flag", role: .destructive) {
                saving = true
                Task {
                    let removed = await model.removeFlag(path: path, camp: camp)
                    saving = false
                    if removed { dismiss() }
                }
            }
            Button("Cancel", role: .cancel) {}
        } message: { Text("Your completed steps and journal stay unchanged.") }
        .onAppear {
            guard words.isEmpty else { return }
            words = profile?.campFlag(path: path, camp: camp)?.words ?? suggestions.first ?? ""
            choosing = words.isEmpty
        }
    }

    private var flag: some View {
        HStack(alignment: .top, spacing: 0) {
            Capsule().fill(Palette.trailPost).frame(width: 8, height: 220)
            Text(clean.isEmpty ? " " : clean)
                .typography(.cardTitle).foregroundStyle(Palette.onGold)
                .multilineTextAlignment(.center).minimumScaleFactor(0.6)
                .dynamicTypeSize(...DynamicTypeSize.accessibility1)
                .padding(.leading, Inset.row).padding(.trailing, Space.section).padding(.vertical, Inset.row)
                .frame(width: 220, height: 124)
                .background(Palette.gold, in: PennantShape())
                .padding(.top, Space.beside)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Your flag")
        .accessibilityValue(clean)
    }

    private var choices: some View {
        VStack(alignment: .leading, spacing: Space.close) {
            ForEach(suggestions.prefix(4), id: \.self) { line in
                let on = line == clean
                Button { withAnimation(Motion.choose(reduceMotion)) { words = line } } label: {
                    Text(line).typography(.label)
                        .foregroundStyle(on ? Palette.accent(for: path) : Palette.ink)
                        .multilineTextAlignment(.leading)
                        .padding(Inset.row)
                        .frame(maxWidth: .infinity, minHeight: Metrics.primaryHeight, alignment: .leading)
                        .choiceSurface(on, path: path)
                }
                .buttonStyle(PressableButtonStyle())
                .accessibilityAddTraits(on ? .isSelected : [])
            }
            TextField("Your own words", text: $words)
                .typography(.body)
                .focused($writing).submitLabel(.done)
                .onChange(of: words) { _, new in
                    if new.count > CampFlag.maximumLength { words = String(new.prefix(CampFlag.maximumLength)) }
                }
                .padding(Inset.row)
                .frame(minHeight: Metrics.primaryHeight)
                .background(Palette.card, in: RoundedRectangle(cornerRadius: Metrics.optionRadius))
                .overlay(RoundedRectangle(cornerRadius: Metrics.optionRadius).strokeBorder(Palette.hairline, lineWidth: Stroke.outline))
                .accessibilityIdentifier("flag.words")
            Text(clean.utf8.count > 512 ? "Those words are too long. Shorten them to keep your flag." : "Up to \(CampFlag.maximumLength) characters.")
                .typography(.caption).foregroundStyle(clean.utf8.count > 512 ? Palette.emberText : Palette.inkSecondary)
        }
    }

    private func plant() {
        guard !saving else { return }
        saving = true
        Task {
            let planted = await model.plantFlag(path: path, camp: camp, words: clean)
            saving = false
            guard planted else { return }
            toasts.show(String(localized: "Your flag is up at Camp \(camp)."))
            dismiss()
        }
    }
}
