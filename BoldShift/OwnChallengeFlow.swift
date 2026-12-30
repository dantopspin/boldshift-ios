import SwiftUI

/// Something they keep putting off, done the way a step is done (DESIGN.md 31, boards 170–174):
/// pick a kind, finish the sentence, then the same page, slide, guess, spark and result.
enum OwnFlow: Identifiable {
    case add
    case open(UUID)
    case finish(UUID)
    var id: String {
        switch self {
        case .add: "own-add"
        case .open(let id): "own-open-\(id)"
        case .finish(let id): "own-finish-\(id)"
        }
    }
}

extension PersonalPractice.Kind {
    /// The four on the page; the fifth is "Something else".
    static let listed: [Self] = [.call, .message, .question, .decline]

    var title: String {
        switch self {
        case .call: String(localized: "A phone call")
        case .message: String(localized: "A message")
        case .question: String(localized: "A question")
        case .decline: String(localized: "Saying no to something")
        case .other: String(localized: "Something else")
        }
    }
    var symbol: String {
        switch self {
        case .call: "phone.fill"
        case .message: "bubble.left.fill"
        case .question: "questionmark"
        case .decline: "hand.raised.fill"
        case .other: "sparkle"
        }
    }
    var question: LocalizedStringKey {
        switch self {
        case .call: "A call to who?"
        case .message: "A message to who?"
        case .question: "Ask who?"
        case .decline: "Say no to what?"
        case .other: "What is it?"
        }
    }
    /// The start of the sentence they finish.
    var opening: LocalizedStringKey? {
        switch self {
        case .call: "Call"
        case .message: "Message"
        case .question: "Ask"
        case .decline: "Say no to"
        case .other: nil
        }
    }
    var example: LocalizedStringKey {
        switch self {
        case .call: "the landlord"
        case .message: "an old friend"
        case .question: "my manager"
        case .decline: "extra work"
        case .other: "Return the jacket"
        }
    }
    /// A rehearsal that fits, when there is one.
    var rehearsal: PracticeSituation? {
        switch self {
        case .call: .call
        case .question: .conversation
        case .decline: .boundary
        case .message, .other: nil
        }
    }
}

extension PersonalPractice {
    /// Where it came from: one name for it on every page.
    var origin: LocalizedStringKey { isFromFriend ? "With your friend" : "Your own challenge" }
    var fullTitle: String {
        switch kind ?? .other {
        case .call: String(localized: "Call \(title)")
        case .message: String(localized: "Message \(title)")
        case .question: String(localized: "Ask \(title)")
        case .decline: String(localized: "Say no to \(title)")
        case .other: title
        }
    }
    /// The headline afterwards: what they did, in plain words.
    var doneTitle: String {
        switch kind ?? .other {
        case .call: String(localized: "You called \(title)")
        case .message: String(localized: "You messaged \(title)")
        case .question: String(localized: "You asked \(title)")
        case .decline: String(localized: "You said no to \(title)")
        case .other: String(localized: "You did it")
        }
    }
}

struct OwnChallengeFlow: View {
    let model: AppModel
    let flow: OwnFlow
    @Environment(\.dismiss) private var dismiss
    private enum Page: Equatable { case pick, words(PersonalPractice.Kind), task(UUID), guess(UUID), started(UUID), finish(UUID) }
    @State private var page: Page?
    @State private var text = ""
    @State private var saving = false
    @State private var committed = 0
    @State private var rehearsing = false
    @State private var practisedLine: (id: UUID, text: String)?
    @State private var removing = false
    /// Kept while finishing: once it's saved, the profile's copy is done and has moved on.
    @State private var finishing: PersonalPractice?
    @State private var sparksBefore = 0
    @FocusState private var writing: Bool
    @AccessibilityFocusState private var titleFocused: Bool

    private var profile: Profile? { if case .ready(let profile) = model.launch { profile } else { nil } }
    private var path: Path { profile?.selectedPath ?? .social }
    private func item(_ id: UUID) -> PersonalPractice? { profile?.personalPractices.first { $0.id == id } }

    var body: some View {
        ZStack {
            switch page {
            case .pick: pick.transition(.opacity)
            case .words(let kind): words(kind).transition(.opacity)
            case .task(let id):
                if let item = item(id) { task(item).transition(.opacity) }
            case .guess(let id):
                NervesQuestion(title: "How nervous are you?", detail: "Just a guess, only for you.", mood: .nervous, path: path,
                               onClose: { dismiss() }, onSkip: { go(.started(id)) }) { guess in
                    Task {
                        await model.guessOwnChallenge(id: id, guess)
                        go(.started(id))
                    }
                }
                .transition(.opacity)
            case .started(let id):
                if let item = item(id) {
                    StartedPage(title: item.fullTitle, path: path, onLeave: { dismiss() }, onFinish: { finish(id) }).transition(.opacity)
                }
            case .finish:
                if let finishing {
                    FinishStepFlow(model: model, subject: .own(finishing), path: path,
                                   completedBefore: profile?.progress(for: path).completedCount ?? 0,
                                   guess: finishing.expected, sparksBefore: sparksBefore,
                                   onAnother: profile?.canAddChallenge(entitled: model.purchases.hasPro) == true ? { go(.pick) } : nil)
                    .transition(.opacity)
                }
            case nil: Color.clear
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .foregroundStyle(Palette.ink)
        .background(Palette.ground.ignoresSafeArea())
        .haptic(.commit, trigger: committed)
        .sound(.commit, trigger: committed)
        .onAppear(perform: open)
        .fullScreenCover(isPresented: $rehearsing) { rehearsal }
    }

    private func open() {
        guard page == nil else { return }
        switch flow {
        case .add: page = .pick
        case .open(let id): page = .task(id)
        case .finish(let id): finish(id)
        }
    }

    private func finish(_ id: UUID) {
        finishing = item(id)
        sparksBefore = profile?.sparks(for: path) ?? 0
        if page == nil { page = .finish(id) } else { go(.finish(id)) }
    }

    private func go(_ next: Page) { withAnimation(Motion.crossFade) { page = next } }

    // MARK: What is it?

    private var pick: some View {
        VStack(spacing: 0) {
            CloseButton { dismiss() }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.horizontal, Inset.page)
                .padding(.top, Space.close)
            GeometryReader { geometry in
                ScrollView {
                    VStack(spacing: Space.section) {
                        Spacer(minLength: 0)
                        VStack(spacing: Space.beside) {
                            PipView(size: min(PipSize.large, max(PipSize.medium, geometry.size.height * 0.2)), mood: .nervous)
                            Text("What do you keep putting off?").typography(.display).accessibilityAddTraits(.isHeader)
                                .accessibilityFocused($titleFocused)
                            Text("Pick the closest one.").typography(.body).foregroundStyle(Palette.inkSecondary)
                        }
                        .multilineTextAlignment(.center)
                        .fixedSize(horizontal: false, vertical: true)
                        Spacer(minLength: 0)
                        VStack(spacing: Space.beside) {
                            ForEach(PersonalPractice.Kind.listed, id: \.self) { kind in
                                Button { choose(kind) } label: {
                                    HStack(spacing: Space.beside) {
                                        Image(systemName: kind.symbol).font(.body.weight(.bold))
                                            .foregroundStyle(Palette.accent(for: path))
                                            .frame(width: Metrics.iconTile, height: Metrics.iconTile)
                                            .background(Palette.tint(for: path), in: RoundedRectangle(cornerRadius: Metrics.iconTileRadius))
                                            .accessibilityHidden(true)
                                        Text(kind.title).typography(.button).multilineTextAlignment(.leading)
                                        Spacer(minLength: 0)
                                    }
                                    .padding(Inset.row)
                                    .contentShape(Rectangle())
                                    .cardSurface()
                                }
                                .buttonStyle(PressableButtonStyle())
                            }
                            TaskLink(title: "Something else", path: path) { choose(.other) }
                        }
                    }
                    .padding(.horizontal, Inset.page)
                    .padding(.vertical, Space.close)
                    .frame(minHeight: geometry.size.height)
                }
                .scrollBounceBehavior(.basedOnSize)
            }
        }
        .onAppear { titleFocused = true }
    }

    private func choose(_ kind: PersonalPractice.Kind) {
        text = model.place.words(for: .own(kind)) ?? ""
        go(.words(kind))
    }

    // MARK: Their words

    private var clean: String { text.split(whereSeparator: \.isWhitespace).joined(separator: " ") }

    private func words(_ kind: PersonalPractice.Kind) -> some View {
        VStack(spacing: 0) {
            BackButton { go(.pick) }
            .disabled(saving)
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal, Inset.page)
            .padding(.top, Space.close)
            ScrollView {
                VStack(alignment: .leading, spacing: Space.section) {
                    VStack(alignment: .leading, spacing: Space.close) {
                        Text(kind.question).typography(.display).accessibilityAddTraits(.isHeader)
                        Text("A few words, only for you.").typography(.body).foregroundStyle(Palette.inkSecondary)
                    }
                    .fixedSize(horizontal: false, vertical: true)
                    HStack(alignment: .firstTextBaseline, spacing: Space.close) {
                        if let opening = kind.opening {
                            Text(opening).typography(.cardTitle).foregroundStyle(Palette.inkSecondary).fixedSize()
                                .accessibilityHidden(true)
                        }
                        TextField(kind.example, text: $text)
                            .typography(.cardTitle)
                            .focused($writing)
                            .submitLabel(.done)
                            .onSubmit { save(kind) }
                            .onChange(of: text) { _, new in
                                if new.count > PersonalPractice.maximumWords { text = String(new.prefix(PersonalPractice.maximumWords)) }
                                else { model.place.keep(new, for: .own(kind)) }
                            }
                            .accessibilityLabel(Text(kind.question))
                            .accessibilityIdentifier("own.words")
                    }
                    .padding(Inset.card)
                    .background(Palette.card, in: RoundedRectangle(cornerRadius: Metrics.chipCardRadius))
                    .overlay(RoundedRectangle(cornerRadius: Metrics.chipCardRadius)
                        .strokeBorder(Palette.accent(for: path), lineWidth: Stroke.selected))
                }
                .padding(.horizontal, Inset.page)
                .padding(.vertical, Space.peer)
            }
            .scrollBounceBehavior(.basedOnSize)
            Button(saving ? "Saving…" : "That's the one") { save(kind) }
                .buttonStyle(PrimaryFillStyle(path: path))
                .disabled(saving || clean.isEmpty)
                .padding(.horizontal, Inset.page)
                .padding(.bottom, Space.beside)
        }
        .task {
            // After the page has settled, so the keyboard doesn't fight the fade.
            do { try await Task.sleep(for: .seconds(0.35)) } catch { return }
            writing = true
        }
    }

    private func save(_ kind: PersonalPractice.Kind) {
        guard !saving, !clean.isEmpty else { return }
        saving = true
        writing = false
        Task {
            let id = await model.addOwnChallenge(kind: kind, words: clean, path: path)
            saving = false
            // Not saved: the words stay here, and the app's own message says what happened.
            guard let id else { return }
            model.place.forget(.own(kind))
            go(.task(id))
        }
    }

    // MARK: The challenge

    private func task(_ item: PersonalPractice) -> some View {
        let shared = item.friendStepID.flatMap { model.curriculum?.shared(StepInvite(stepID: $0)) }
        return TaskPage(scene: shared?.scene ?? item.scene, second: shared.flatMap { model.curriculum?.isSecond($0) } ?? false,
                 step: (profile?.progress(for: path).completedCount ?? 0) + 1, path: path, saving: saving, start: "Start",
                 onStart: { start(item) }, onClose: { dismiss() }) {
            VStack(alignment: .leading, spacing: Space.peer) {
                VStack(alignment: .leading, spacing: Space.close) {
                    Text(item.origin).typography(.caption).textCase(.uppercase).tracking(0.5).foregroundStyle(Palette.goldText)
                    Text(item.fullTitle).typography(.display).accessibilityAddTraits(.isHeader)
                        .accessibilityIdentifier("own.title")
                    if let shared {
                        Text(shared.description).typography(.body).foregroundStyle(Palette.inkSecondary)
                            .accessibilityIdentifier("own.instruction")
                    }
                    ViewThatFits(in: .horizontal) {
                        HStack(spacing: Space.peer) { links(item) }
                        VStack(alignment: .leading, spacing: 0) { links(item) }
                    }
                }
                .fixedSize(horizontal: false, vertical: true)
                if let practisedLine, practisedLine.id == item.id {
                    SayCard(title: "The line you practised", text: practisedLine.text)
                } else if let say = shared?.say {
                    SayCard(text: say)
                } else if !item.isFromFriend {
                    TrueLine(text: "This one is yours, beside your 60 steps.")
                }
                Text("Only practise in a safe, appropriate setting. You can stop at any time.")
                    .typography(.caption).foregroundStyle(Palette.inkSecondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .alert("Let this one go?", isPresented: $removing) {
            Button("Let it go", role: .destructive) {
                Task { if await model.removeOwnChallenge(id: item.id) { dismiss() } }
            }
            Button("Keep it", role: .cancel) {}
        } message: { Text("It leaves your trail. Your sparks and steps stay.") }
    }

    @ViewBuilder private func links(_ item: PersonalPractice) -> some View {
        if (item.kind ?? .other).rehearsal != nil {
            TaskLink(title: "Practise it first", path: path) { rehearsing = true }.disabled(saving)
        }
        TaskLink(title: "Let it go", path: path) { removing = true }.disabled(saving)
    }

    private func start(_ item: PersonalPractice) {
        guard !saving else { return }
        saving = true
        Task {
            let started = await model.startOwnChallenge(id: item.id)
            saving = false
            guard started else { dismiss(); return }
            committed += 1
            go(.guess(item.id))
        }
    }

    @ViewBuilder private var rehearsal: some View {
        if case .task(let id) = page, let situation = item(id)?.kind?.rehearsal {
            NavigationStack {
                RehearsalView(situation: situation, path: path, backTitle: "Back to my challenge", onPractisedLine: { practisedLine = (id, $0) })
            }
        }
    }
}

/// Under way: "I did it", or back beside the trail.
struct OwnChallengeTray: View {
    let model: AppModel
    let item: PersonalPractice
    let path: Path
    let onFinish: () -> Void
    let onClose: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: Space.section) {
            VStack(alignment: .leading, spacing: Space.close) {
                Text(item.origin).typography(.caption).textCase(.uppercase).tracking(0.5).foregroundStyle(Palette.goldText)
                Text(item.fullTitle).typography(.display).accessibilityAddTraits(.isHeader)
                Text("Stop whenever you need to.").typography(.body).foregroundStyle(Palette.inkSecondary)
            }
            .fixedSize(horizontal: false, vertical: true)
            VStack(spacing: Space.close) {
                Button("I did it", action: onFinish).buttonStyle(PrimaryFillStyle(path: path))
                QuietButton(title: "Save it for later") {
                    Task {
                        await model.putBackOwnChallenge(id: item.id)
                        onClose()
                    }
                }
            }
            .disabled(model.busy)
        }
    }
}

/// One of theirs, waiting: a small wooden sign beside the trail. No date, no count, no reminder.
struct OwnSign: View {
    let item: PersonalPractice
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            VStack(spacing: 0) {
                VStack(spacing: 0) {
                    Text(item.isUnderWay ? "Doing it" : item.isFromFriend ? "Together" : "Yours").typography(.caption).textCase(.uppercase)
                        .foregroundStyle(Palette.signInk)
                    Text(item.fullTitle).typography(.caption).foregroundStyle(Palette.signInk)
                        .lineLimit(2).minimumScaleFactor(0.8)
                        .multilineTextAlignment(.center)
                        .fixedSize(horizontal: false, vertical: true)
                }
                .padding(Space.close)
                .frame(width: 92)
                .background(Palette.propWoodLight, in: RoundedRectangle(cornerRadius: Metrics.labelRadius))
                .overlay(RoundedRectangle(cornerRadius: Metrics.labelRadius).strokeBorder(Palette.pipOutline, lineWidth: Stroke.selected))
                Rectangle().fill(Palette.propTrunk).frame(width: 7, height: 20)
            }
            .dynamicTypeSize(.large) // part of the picture; large text has its own card
            .contentShape(Rectangle())
        }
        .buttonStyle(PressableButtonStyle())
        .accessibilityLabel(item.isUnderWay ? "Doing it now: \(item.fullTitle)" : item.isFromFriend ? "With your friend: \(item.fullTitle)" : "Your own challenge: \(item.fullTitle)")
        .accessibilityIdentifier("own.sign")
    }
}

/// All of them, from Practice: waiting first, then done.
struct OwnChallengesView: View {
    let model: AppModel
    @State private var cover: OwnFlow?
    private enum Sheet: Identifiable {
        case underWay(PersonalPractice), pro, welcome(last: Bool)
        var id: String { switch self { case .underWay(let item): item.id.uuidString; case .pro: "pro"; case .welcome: "welcome" } }
    }
    @State private var sheet: Sheet?
    @State private var coverAfterSheet: OwnFlow?
    @State private var plansOpen = false
    @State private var removing: PersonalPractice?
    private var profile: Profile? { if case .ready(let profile) = model.launch { profile } else { nil } }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: Space.peer) {
                ScreenTitle("Your own challenges", subtitle: String(localized: "Things you chose yourself · private"))
                if let profile {
                    let done = Array(profile.personalPractices.filter { !$0.isOpen }.reversed())
                    if profile.personalPractices.isEmpty {
                        Text("Nothing here yet. Add the one you keep putting off.")
                            .typography(.body).foregroundStyle(Palette.inkSecondary)
                    }
                    ForEach(profile.openChallenges) { item in waiting(item, path: profile.selectedPath) }
                    if !done.isEmpty {
                        VStack(alignment: .leading, spacing: Space.beside) {
                            Eyebrow("Done")
                            LazyVStack(spacing: 0) {
                                ForEach(done) { item in
                                    row(item, profile: profile)
                                    if item.id != done.last?.id { Divider() }
                                }
                            }
                            .padding(.horizontal, Inset.button)
                            .cardSurface()
                        }
                    }
                    let free = profile.canAddChallenge(entitled: model.purchases.hasPro)
                    VStack(alignment: .leading, spacing: Space.close) {
                        let add = Button("Add a challenge") { if free { cover = .add } else { plansOpen = true; sheet = .pro } }
                            .disabled(!model.purchases.checked && !free)
                        // "I did it" is the main button while one is under way.
                        if profile.openChallenges.contains(where: \.isUnderWay) {
                            add.buttonStyle(SecondaryFillStyle())
                        } else {
                            add.buttonStyle(PrimaryFillStyle(path: profile.selectedPath))
                        }
                        if !free {
                            Text("One at a time is free. Add more with Pro, or finish this one first.")
                                .typography(.caption).foregroundStyle(Palette.inkSecondary)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                    }
                }
            }
            .padding(.horizontal, Inset.page)
            .padding(.bottom, Space.section)
        }
        .navigationTitle("Your own challenges")
        .navigationBarTitleDisplayMode(.inline)
        .brandPage()
        .toolbar {
            ToolbarItem(placement: .principal) { Color.clear.frame(width: 1, height: 1).accessibilityHidden(true) }
        }
        .fullScreenCover(item: $cover) { OwnChallengeFlow(model: model, flow: $0).holdClimbRoute(model) }
        .sheet(item: $sheet, onDismiss: sheetDismissed) { current in
            switch current {
            case .underWay(let item):
                TrayContainer {
                    OwnChallengeTray(model: model, item: item, path: profile?.selectedPath ?? .social,
                                     onFinish: { coverAfterSheet = .finish(item.id); sheet = nil }, onClose: { sheet = nil })
                }
            case .pro:
                if let profile { ProView(model: model, profile: profile, backTitle: "Back to my challenges",
                                               reason: .own(profile.openChallenges.first { !$0.isFromFriend }?.fullTitle)).holdClimbRoute(model) }
            case .welcome(let last):
                if let profile {
                    WelcomeOfferSheet(model: model, profile: profile, backTitle: "Back to my challenges", isLast: last).holdClimbRoute(model)
                }
            }
        }
        .alert("Remove this one?", isPresented: Binding(get: { removing != nil }, set: { if !$0 { removing = nil } }), presenting: removing) { item in
            Button("Remove", role: .destructive) { Task { await model.removeOwnChallenge(id: item.id) } }
            Button("Keep it", role: .cancel) {}
        } message: { item in
            Text(item.litSpark ? "Its spark goes with it. This can't be undone." : "This can't be undone.")
        }
    }

    private func sheetDismissed() {
        if plansOpen {
            plansOpen = false
            if let last = model.plansClosed() { sheet = .welcome(last: last); return }
        }
        cover = coverAfterSheet
        coverAfterSheet = nil
    }

    /// The one under way carries its own "I did it", so what comes next is on the page.
    private func waiting(_ item: PersonalPractice, path: Path) -> some View {
        VStack(spacing: 0) {
            waitingRow(item)
            if item.isUnderWay {
                Button("I did it") { cover = .finish(item.id) }
                    .buttonStyle(PrimaryFillStyle(path: path))
                    .padding([.horizontal, .bottom], Inset.card)
            }
        }
        .cardSurface()
    }

    private func waitingRow(_ item: PersonalPractice) -> some View {
        Button { if item.isUnderWay { sheet = .underWay(item) } else { cover = .open(item.id) } } label: {
            HStack(spacing: Space.beside) {
                VStack(alignment: .leading, spacing: Space.tight) {
                    Text(item.isUnderWay ? "Doing it now" : item.isFromFriend ? "With your friend" : "Waiting for you").typography(.caption).textCase(.uppercase)
                        .foregroundStyle(Palette.inkSecondary)
                    Text(item.fullTitle).typography(.cardTitle).multilineTextAlignment(.leading)
                }
                .fixedSize(horizontal: false, vertical: true)
                Spacer(minLength: 0)
                Image(systemName: "chevron.right").font(.footnote.weight(.bold)).foregroundStyle(Palette.disabledMark)
                    .accessibilityHidden(true)
            }
            .padding(Inset.card)
            .contentShape(Rectangle())
        }
        .buttonStyle(PressableButtonStyle())
    }

    private func row(_ item: PersonalPractice, profile: Profile) -> some View {
        let day = item.completedDay.flatMap { model.formattedDate(for: profile, day: $0) }
        let result: String? = item.outcome == .better ? String(localized: "Easier than you guessed") : nil
        return HStack(spacing: Space.close) {
            BraveMomentRow(title: item.fullTitle, detail: [day, result].compactMap(\.self).joined(separator: " · "))
            Button { removing = item } label: {
                Image(systemName: "trash").foregroundStyle(Palette.inkSecondary)
                    .frame(width: Metrics.minTapTarget, height: Metrics.minTapTarget)
                    .contentShape(Rectangle())
            }
            .buttonStyle(PressableButtonStyle())
            .accessibilityLabel("Remove \(item.fullTitle)")
        }
        .padding(.vertical, Space.beside)
    }
}
