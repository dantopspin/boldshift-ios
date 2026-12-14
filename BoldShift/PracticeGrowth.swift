import SwiftUI

struct PracticeView: View {
    let model: AppModel
    let preferred: PracticeSituation?
    private var selectedPath: Path {
        if case .ready(let profile) = model.launch { return profile.selectedPath }
        return .social
    }
    /// The situation chosen in onboarding, or the one that fits the current path.
    private var suggestion: PracticeSituation {
        if let preferred { return preferred }
        switch selectedPath {
        case .social: return .conversation
        case .speaking: return .presentation
        case .assertiveness: return .boundary
        }
    }
    private var others: [PracticeSituation] {
        PracticeSituation.allCases.filter { $0 != suggestion }
    }
    private let columns = [GridItem(.flexible(), spacing: 10), GridItem(.flexible(), spacing: 10)]

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 18) {
                    ScreenTitle("Practice", subtitle: String(localized: "Rehearse in private, then try it for real."))
                    suggested(suggestion)
                    VStack(alignment: .leading, spacing: Metrics.small) {
                        Eyebrow("Situations").padding(.leading, Metrics.tight)
                        LazyVGrid(columns: columns, spacing: 10) {
                            ForEach(others, id: \.self) { situation in
                                tile(situation.title, detail: String(localized: "3 short parts"), icon: situation.icon) {
                                    RehearsalView(situation: situation, path: selectedPath)
                                }
                            }
                            tile(String(localized: "Your own situation"), detail: String(localized: "Write it yourself"), icon: .write) {
                                PersonalPracticeView(model: model)
                            }
                        }
                    }
                }
                .padding(.horizontal, Metrics.pageInset)
                .padding(.bottom, Metrics.large)
            }
            .foregroundStyle(Palette.ink)
            .background(Palette.ground.ignoresSafeArea())
            .toolbar(.hidden, for: .navigationBar)
        }
    }

    /// Mockup 4: the suggested rehearsal in a gold card with Pip and one button.
    private func suggested(_ situation: PracticeSituation) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: Metrics.medium) {
                PipView(size: 60, glow: false)
                VStack(alignment: .leading, spacing: 2) {
                    Text("Suggested for you")
                        .typography(.caption).textCase(.uppercase).tracking(0.5)
                        .foregroundStyle(Palette.goldText)
                    Text(situation.title).typography(.title)
                }
            }
            Text("Pip plays the other person. Choose your replies; nothing is recorded or saved.")
                .typography(.body).foregroundStyle(Palette.inkSecondary)
                .fixedSize(horizontal: false, vertical: true)
            NavigationLink("Start rehearsal") {
                RehearsalView(situation: situation, path: selectedPath)
            }
            .buttonStyle(PrimaryFillStyle(path: selectedPath))
        }
        .padding(Metrics.cardPadding)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Palette.goldTint, in: RoundedRectangle(cornerRadius: Metrics.cardRadius))
    }

    private func tile<Destination: View>(_ title: String, detail: String, icon: BrandIcon.Kind,
                                         @ViewBuilder destination: () -> Destination) -> some View {
        NavigationLink(destination: destination) {
            VStack(alignment: .leading, spacing: 10) {
                IconTile(kind: icon, path: selectedPath)
                Spacer(minLength: 0)
                VStack(alignment: .leading, spacing: 1) {
                    Text(title).typography(.label).multilineTextAlignment(.leading)
                        .fixedSize(horizontal: false, vertical: true)
                    Text(detail).typography(.caption).foregroundStyle(Palette.inkSecondary)
                }
            }
            .padding(14)
            .frame(maxWidth: .infinity, minHeight: 100, alignment: .topLeading)
            .foregroundStyle(Palette.ink)
            .background(Palette.card, in: RoundedRectangle(cornerRadius: Metrics.cardRadius))
            .shadow(color: Palette.ink.opacity(0.05), radius: 12, y: 8)
        }
        .buttonStyle(PressableButtonStyle())
    }
}

private extension PracticeSituation {
    var icon: BrandIcon.Kind {
        switch self {
        case .conversation: .practice
        case .group: .group
        case .call: .phone
        case .presentation: .present
        case .boundary: .boundary
        case .interview: .interview
        }
    }
    var symbol: String {
        switch self {
        case .conversation: "bubble.left.and.bubble.right"
        case .group: "person.3"
        case .call: "phone"
        case .presentation: "person.wave.2"
        case .boundary: "hand.raised"
        case .interview: "person.crop.rectangle"
        }
    }
}

private struct RehearsalView: View {
    let situation: PracticeSituation
    let path: Path
    @Environment(\.dismiss) private var dismiss
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var step: Step = .prepare
    private enum Step: Int { case prepare, respond, reflect }

    var body: some View {
        ScrollViewReader { proxy in
            ScrollView {
                VStack(alignment: .leading, spacing: Metrics.large) {
                    SegmentBar(done: step.rawValue, current: step.rawValue, path: path)
                        .accessibilityLabel("Rehearsal progress")
                        .accessibilityValue("Part \(step.rawValue + 1) of 3")
                        .id("rehearsal-top")
                    PipView(size: Metrics.practicePip)
                    exercise
                        .id(step)
                        .transition(.opacity)
                    Text("Scripted practice. Nothing is recorded, analyzed or saved.")
                        .typography(.caption).foregroundStyle(Palette.inkSecondary)
                }
                .padding(Metrics.pageInset)
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            .onChange(of: step) { _, _ in proxy.scrollTo("rehearsal-top", anchor: .top) }
        }
        .safeAreaInset(edge: .bottom, spacing: 0) {
            VStack(spacing: Metrics.small) {
                PrimaryButton(title: step == .prepare ? String(localized: "Try a response") : step == .respond ? String(localized: "Review my response") : String(localized: "Done practicing"),
                              path: path) {
                    switch step {
                    case .prepare: move(.respond)
                    case .respond: move(.reflect)
                    case .reflect: dismiss()
                    }
                }
                Button(step == .reflect ? "Practise again" : "End practice") {
                    if step == .reflect { move(.prepare) } else { dismiss() }
                }
                .typography(.button)
                .foregroundStyle(Palette.inkSecondary)
                .frame(maxWidth: .infinity, minHeight: Metrics.minTapTarget)
            }
            .padding(Metrics.pageInset)
            .background(.regularMaterial)
        }
        .navigationTitle(situation.title)
        .navigationBarTitleDisplayMode(.inline)
        .foregroundStyle(Palette.ink)
        .background(Palette.ground.ignoresSafeArea())
    }

    private func move(_ next: Step) {
        withAnimation(reduceMotion ? nil : Motion.smooth) { step = next }
    }

    @ViewBuilder private var exercise: some View {
        switch step {
        case .prepare:
            Text("Prepare").typography(.display).accessibilityAddTraits(.isHeader)
            promptCard("Try opening with", message: opening)
            Text("Practice privately in your own words. You do not have to act until it is safe and appropriate.")
                .typography(.body)
        case .respond:
            Text("Your turn").typography(.display).accessibilityAddTraits(.isHeader)
            promptCard("Pip · scripted response", message: prompt)
            Text("Respond out loud, silently or in your usual communication method. Take as much time as you need.")
                .typography(.body)
        case .reflect:
            Text("What did you notice?").typography(.display).accessibilityAddTraits(.isHeader)
            Text("Did you express your main point clearly? It is fine to pause, ask for time or stop.")
                .typography(.body)
            Text("You can try again, or return to your day. There is no score.")
                .typography(.body)
        }
    }

    private func promptCard(_ label: String, message: String) -> some View {
        VStack(alignment: .leading, spacing: Metrics.medium) {
            Text(label).typography(.caption).foregroundStyle(Palette.inkSecondary)
            Text(message).typography(.title)
        }
        .padding(Metrics.cardPadding)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Palette.card, in: RoundedRectangle(cornerRadius: Metrics.cardRadius))
    }

    private var prompt: String {
        switch situation {
        case .conversation: "Pretty good, thanks. What about you?"
        case .group: "What do you think we should do?"
        case .call: "Hello, how can I help?"
        case .presentation: "What is the one thing you want us to remember?"
        case .boundary: "Could you do it another day instead?"
        case .interview: "Can you give me an example?"
        }
    }

    private var opening: String {
        switch situation {
        case .conversation: "Hi, how has your day been?"
        case .group: "I'd like to add one thought."
        case .call: "Hello, I'm calling to ask about…"
        case .presentation: "Today I'd like to share one idea."
        case .boundary: "Thanks for asking. That doesn't work for me."
        case .interview: "One experience I'd like to tell you about is…"
        }
    }
}

struct ReflectionTarget: Identifiable {
    let path: Path
    let completion: Completion
    var id: Int { completion.challengeID }
}

private extension ReflectionMood {
    var title: String {
        switch self {
        case .positive: String(localized: "Positive")
        case .calm: String(localized: "Calm")
        case .mixed: String(localized: "Mixed")
        case .difficult: String(localized: "Difficult")
        }
    }
}

/// Growth as in mockup 5: one stats card with the camp bar, this month with a spark
/// for each practised day, and the latest journal entry.
struct GrowthView: View {
    let model: AppModel
    let profile: Profile
    @State private var reflection: ReflectionTarget?
    private var path: Path { profile.selectedPath }
    private var progress: PathProgress { profile.progress(for: path) }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: Metrics.medium + 4) {
                    ScreenTitle("Growth", subtitle: path.title)
                    statsCard
                    TimelineView(.periodic(from: .now, by: 60)) { context in
                        MonthCalendar(model: model, profile: profile, now: context.date)
                    }
                    journal
                }
                .padding(.horizontal, Metrics.pageInset)
                .padding(.bottom, Metrics.large)
            }
            .foregroundStyle(Palette.ink)
            .background(Palette.ground.ignoresSafeArea())
            .toolbar(.hidden, for: .navigationBar)
            .sheet(item: $reflection) { target in ReflectionEditor(model: model, target: target) }
        }
    }

    private var campsReached: Int { progress.camps.filter { $0.reached && !$0.isSummit }.count }
    private var daysPractised: Int { Set(progress.completions.map(\.dayOrdinal)).count }

    private var statsCard: some View {
        let next = min(campsReached + 1, 8)
        let away = next * 7 - progress.completedCount
        let name = model.curriculum?.campName(path: path, number: next) ?? ""
        return VStack(alignment: .leading, spacing: 14) {
            HStack(alignment: .top, spacing: Metrics.small) {
                stat("\(progress.completedCount)", of: "/ 60", label: "steps done")
                stat("\(campsReached)", of: "/ 8", label: "camps reached")
                stat("\(daysPractised)", of: nil, label: "days practised")
            }
            CampBar(done: progress.completedCount, path: path)
            Text(progress.reachedSummit ? String(localized: "Summit reached. Look how far you've come.")
                 : campsReached >= 8 ? String(localized: "\(60 - progress.completedCount) steps to the summit")
                 : String(localized: "\(away) steps to Camp \(next) · \(name)"))
                .typography(.caption).foregroundStyle(Palette.inkSecondary)
        }
        .padding(.horizontal, Metrics.cardPadding).padding(.vertical, Metrics.medium + 4)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Palette.card, in: RoundedRectangle(cornerRadius: Metrics.cardRadius))
        .accessibilityElement(children: .combine)
    }

    private func stat(_ value: String, of total: String?, label: LocalizedStringKey) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            HStack(alignment: .firstTextBaseline, spacing: 3) {
                Text(value).typography(.title)
                if let total { Text(total).typography(.label).foregroundStyle(Palette.inkSecondary) }
            }
            Text(label).typography(.caption).foregroundStyle(Palette.inkSecondary)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private var latest: ReflectionTarget? {
        let all = Path.allCases.flatMap { item in profile.progress(for: item).completions.map { ReflectionTarget(path: item, completion: $0) } }
        return all.max { $0.completion.dayOrdinal < $1.completion.dayOrdinal }
    }

    private var journal: some View {
        VStack(alignment: .leading, spacing: Metrics.small) {
            Eyebrow("Journal").padding(.leading, Metrics.tight)
            if let latest {
                Button { reflection = latest } label: { JournalCard(model: model, profile: profile, target: latest) }
                    .buttonStyle(PressableButtonStyle())
            }
            VStack(spacing: 0) {
                NavigationLink { JournalView(model: model) } label: { row(.write, "All entries") }
                Divider().padding(.leading, 60)
                NavigationLink { SkillCheckInView(model: model) } label: { row(.haptic, "Skill check-in") }
                if progress.completedCount > 0 {
                    Divider().padding(.leading, 60)
                    NavigationLink { CampPosterView(completedCount: progress.completedCount) } label: { row(.backup, "Progress poster") }
                }
            }
            .padding(.horizontal, 14)
            .background(Palette.card, in: RoundedRectangle(cornerRadius: Metrics.cardRadius))
        }
    }

    private func row(_ kind: BrandIcon.Kind, _ title: LocalizedStringKey) -> some View {
        HStack {
            RowLabel(kind: kind, path: path, title: title)
            Spacer()
            Image(systemName: "chevron.right").font(.footnote.weight(.bold)).foregroundStyle(Palette.disabledMark)
                .accessibilityHidden(true)
        }
        .frame(minHeight: Metrics.rowHeight)
        .contentShape(Rectangle())
        .foregroundStyle(Palette.ink)
    }
}

/// The bar under the stats: filled to the steps done, with a tick at each camp.
struct CampBar: View {
    let done: Int
    let path: Path
    var body: some View {
        GeometryReader { geometry in
            ZStack(alignment: .leading) {
                Capsule().fill(Palette.track)
                ForEach(1..<8, id: \.self) { camp in
                    Capsule().fill(Palette.hairline).frame(width: 2, height: 14)
                        .offset(x: geometry.size.width * CGFloat(camp) / 8 - 1)
                }
                Capsule().fill(Palette.fill(for: path))
                    .frame(width: max(8, geometry.size.width * CGFloat(done) / 60))
            }
        }
        .frame(height: 8)
        .accessibilityHidden(true)
    }
}

/// This month, weeks in the user's order; a practised day gets a gold spark, today a ring.
private struct MonthCalendar: View {
    let model: AppModel
    let profile: Profile
    let now: Date
    private var calendar: Calendar {
        var value = Calendar.current
        value.timeZone = TimeZone(identifier: profile.timezoneID) ?? .current
        return value
    }
    private var practised: Set<Int> { Set(profile.progress(for: profile.selectedPath).completions.map(\.dayOrdinal)) }

    var body: some View {
        let month = calendar.dateInterval(of: .month, for: now)!
        let days = calendar.range(of: .day, in: .month, for: now)!.count
        let lead = (calendar.component(.weekday, from: month.start) - calendar.firstWeekday + 7) % 7
        let symbols = calendar.veryShortStandaloneWeekdaySymbols
        let ordered = Array(symbols[(calendar.firstWeekday - 1)...] + symbols[..<(calendar.firstWeekday - 1)])
        let today = calendar.component(.day, from: now)
        let columns = Array(repeating: GridItem(.flexible(), spacing: Metrics.tight), count: 7)
        VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .firstTextBaseline) {
                Text(now.formatted(.dateTime.month(.wide))).typography(.cardTitle)
                Spacer()
                Text("Each practised day gets a spark").typography(.caption).foregroundStyle(Palette.inkSecondary)
            }
            LazyVGrid(columns: columns, spacing: 2) {
                // Each cell needs its own identity: header, blanks and days share one grid.
                ForEach(Array(ordered.enumerated()).map { (1000 + $0.offset, $0.element) }, id: \.0) { index, symbol in
                    Text(symbol).typography(.caption).foregroundStyle(Palette.inkSecondary).accessibilityHidden(true)
                }
                ForEach((0..<lead).map { -100 - $0 }, id: \.self) { _ in Color.clear.frame(height: 40) }
                ForEach(1...days, id: \.self) { day in
                    let date = calendar.date(byAdding: .day, value: day - 1, to: month.start)!
                    let ordinal = model.day(for: profile, date: date.addingTimeInterval(12 * 3600))
                    cell(day: day, today: day == today, future: day > today,
                         done: ordinal.map { practised.contains($0) } ?? false, date: date)
                }
            }
        }
        .padding(.horizontal, Metrics.cardPadding).padding(.vertical, Metrics.medium + 4)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Palette.card, in: RoundedRectangle(cornerRadius: Metrics.cardRadius))
    }

    private func cell(day: Int, today: Bool, future: Bool, done: Bool, date: Date) -> some View {
        VStack(spacing: 1) {
            Text("\(day)").typography(.caption)
                .fontWeight(today || done ? .heavy : .semibold)
                .foregroundStyle(today ? Palette.action(for: profile.selectedPath) : future ? Palette.disabledMark : Palette.inkSecondary)
            if done {
                SparkleShape().fill(Palette.gold).frame(width: 9, height: 9)
            }
        }
        .frame(maxWidth: .infinity, minHeight: 40)
        .background {
            if today || done {
                RoundedRectangle(cornerRadius: Metrics.optionRadius)
                    .fill(Palette.tint(for: profile.selectedPath))
                    .overlay {
                        if today {
                            RoundedRectangle(cornerRadius: Metrics.optionRadius)
                                .strokeBorder(Palette.fill(for: profile.selectedPath), lineWidth: 2)
                        }
                    }
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text(date, format: .dateTime.month(.wide).day()))
        .accessibilityValue(done ? "Practised" : today ? "Today" : "")
    }
}

/// The latest step with its rating and note, as on mockup 5.
private struct JournalCard: View {
    let model: AppModel
    let profile: Profile
    let target: ReflectionTarget
    private var title: String {
        model.curriculum?.ordered(target.path).first { $0.id == target.completion.challengeID }?.title ?? ""
    }
    private var step: Int {
        (model.curriculum?.ordered(target.path).firstIndex { $0.id == target.completion.challengeID } ?? 0) + 1
    }
    private var when: String {
        let today = model.day(for: profile)
        return today == target.completion.dayOrdinal ? String(localized: "Today · Step \(step)") : String(localized: "Step \(step)")
    }
    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                Text(when).typography(.caption).textCase(.uppercase).foregroundStyle(Palette.goldText)
                Spacer()
                if let rating = target.completion.rating {
                    Text(rating == .easy ? "Too easy" : rating == .right ? "Just right" : "Too hard")
                        .typography(.caption)
                        .foregroundStyle(Palette.action(for: target.path))
                        .padding(.horizontal, Metrics.small).padding(.vertical, 3)
                        .background(Palette.tint(for: target.path), in: RoundedRectangle(cornerRadius: Metrics.labelRadius))
                }
            }
            Text(title).typography(.label)
            Text(target.completion.reflection.map { "\u{201C}\($0)\u{201D}" } ?? String(localized: "Add a note about how it went"))
                .typography(.label).fontWeight(.semibold).italic(target.completion.reflection != nil)
                .foregroundStyle(target.completion.reflection == nil ? Palette.action(for: target.path) : Palette.inkSecondary)
                .lineLimit(3)
                .multilineTextAlignment(.leading)
        }
        .padding(.horizontal, Metrics.medium + 4).padding(.vertical, 14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Palette.journal, in: RoundedRectangle(cornerRadius: Metrics.cardRadius))
        .overlay(RoundedRectangle(cornerRadius: Metrics.cardRadius).strokeBorder(Palette.journalLine, lineWidth: 1.5))
        .foregroundStyle(Palette.ink)
    }
}

struct JournalView: View {
    let model: AppModel
    private var profile: Profile? {
        if case .ready(let profile) = model.launch { return profile }
        return nil
    }
    @State private var reflection: ReflectionTarget?
    @State private var pathFilter: Path?
    @State private var moodFilter: ReflectionMood?
    @State private var notesOnly = false

    private struct Month: Identifiable {
        let date: Date
        let entries: [ReflectionTarget]
        var id: Date { date }
    }
    private var civilCalendar: Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = .gmt
        return calendar
    }
    private func date(_ completion: Completion) -> Date {
        Date(timeIntervalSince1970: Double(completion.dayOrdinal) * 86_400)
    }
    private var months: [Month] {
        guard let profile else { return [] }
        let paths: [Path] = pathFilter.map { [$0] } ?? Path.allCases
        var entries: [ReflectionTarget] = []
        for path in paths {
            for completion in profile.progress(for: path).completions {
                if notesOnly && completion.reflection == nil && completion.mood == nil { continue }
                if let moodFilter, completion.mood != moodFilter { continue }
                entries.append(ReflectionTarget(path: path, completion: completion))
            }
        }
        let calendar = civilCalendar
        var groups: [Date: [ReflectionTarget]] = [:]
        for item in entries {
            let day = date(item.completion)
            let month = calendar.dateInterval(of: .month, for: day)?.start ?? day
            groups[month, default: []].append(item)
        }
        return groups.keys.sorted(by: >).map { key in
            let sorted = (groups[key] ?? []).sorted(by: newestFirst)
            return Month(date: key, entries: sorted)
        }
    }

    private func newestFirst(_ lhs: ReflectionTarget, _ rhs: ReflectionTarget) -> Bool {
        let left = lhs.completion.dayOrdinal, right = rhs.completion.dayOrdinal
        return left == right ? lhs.id < rhs.id : left > right
    }
    var body: some View {
        let visibleMonths = months
        List {
            journalFilters(isEmpty: visibleMonths.isEmpty)
            ForEach(visibleMonths) { month in
                Section(monthTitle(month.date)) {
                    ForEach(month.entries) { item in
                        Button { reflection = item } label: { entryRow(item) }
                            .buttonStyle(PressableButtonStyle())
                    }
                }
            }
        }
        .navigationTitle("Journal")
        .brandPage()
        .sheet(item: $reflection) { target in
            ReflectionEditor(model: model, target: target)
        }
    }

    private func journalFilters(isEmpty: Bool) -> some View {
    Section("Filters") {
        Picker("Path", selection: $pathFilter) {
            Text("All paths").tag(nil as Path?)
            ForEach(Path.allCases, id: \.self) { path in
                Text(path.title).tag(Optional(path))
            }
        }
        Picker("Mood", selection: $moodFilter) {
            Text("All moods").tag(nil as ReflectionMood?)
            ForEach(ReflectionMood.allCases, id: \.self) { mood in
                Text(mood.title).tag(Optional(mood))
            }
        }
        Toggle("Reflections only", isOn: $notesOnly)
        if isEmpty {
            Text("No matching entries. Completed steps appear here, and reflections are always optional.")
                .foregroundStyle(Palette.inkSecondary)
        }
    }

    }

    private func monthTitle(_ date: Date) -> String {
        let formatter = DateFormatter()
        formatter.calendar = civilCalendar
        formatter.timeZone = .gmt
        formatter.setLocalizedDateFormatFromTemplate("MMMM yyyy")
        return formatter.string(from: date)
    }

    private func entryRow(_ item: ReflectionTarget) -> some View {
        VStack(alignment: .leading, spacing: Metrics.small) {
            Text(model.curriculum?.ordered(item.path).first(where: { $0.id == item.id })?.title ?? "Completed step")
                .typography(.cardTitle)
            Text(item.path.title + " · " + item.completion.variant.title)
                .typography(.caption).foregroundStyle(Palette.inkSecondary)
            if let mood = item.completion.mood {
                Text(mood.title).typography(.caption).foregroundStyle(Palette.inkSecondary)
            }
            Text(item.completion.reflection == nil ? "Add reflection" : "View or edit reflection")
                .typography(.caption)
        }
        .frame(maxWidth: .infinity, minHeight: Metrics.minTapTarget, alignment: .leading)
        .foregroundStyle(Palette.ink)
    }
}

struct ReflectionEditor: View {
    let model: AppModel
    let target: ReflectionTarget
    @Environment(\.dismiss) private var dismiss
    @Environment(ToastCenter.self) private var toasts
    @State private var note: String
    @State private var mood: ReflectionMood?
    @State private var saving = false
    @State private var discarding = false
    private var hasChanges: Bool { note != (target.completion.reflection ?? "") || mood != target.completion.mood }
    init(model: AppModel, target: ReflectionTarget) {
        self.model = model
        self.target = target
        _note = State(initialValue: target.completion.reflection ?? "")
        _mood = State(initialValue: target.completion.mood)
    }
    var body: some View {
        NavigationStack {
            Form {
                Section("How did it feel? (optional)") {
                    Picker("Mood", selection: $mood) {
                        Text("Not specified").tag(nil as ReflectionMood?)
                        ForEach(ReflectionMood.allCases, id: \.self) { value in
                            Text(value.title).tag(Optional(value))
                        }
                    }
                }
                Section("What did you notice?") {
                    TextEditor(text: $note)
                        .frame(minHeight: Metrics.primaryHeight * 3)
                        .accessibilityLabel("Private reflection")
                    DictationButton(path: target.path) { words in
                        note = note.isEmpty ? words : note + (note.hasSuffix(" ") ? "" : " ") + words
                    }
                    .padding(.vertical, Metrics.tight)
                    Text("Optional. Saved on this device. Leave blank to remove the reflection.")
                        .typography(.caption)
                }
            }
            .disabled(saving)
            .navigationTitle("Reflection")
            .brandPage()
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { if hasChanges { discarding = true } else { dismiss() } }.disabled(saving)
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save") {
                        saving = true
                        Task {
                            let saved = await model.reflect(path: target.path, id: target.completion.challengeID, note: note, mood: mood)
                            saving = false
                            if saved {
                                toasts.show(String(localized: "Note saved"))
                                dismiss()
                            }
                        }
                    }
                    .disabled(saving || note.utf8.count > 16_384)
                }
            }
            .interactiveDismissDisabled(saving || hasChanges)
            .confirmationDialog("Discard unsaved changes?", isPresented: $discarding, titleVisibility: .visible) {
                Button("Discard", role: .destructive) { dismiss() }
                Button("Keep editing", role: .cancel) {}
            }
        }
    }
}

private struct PersonalPracticeView: View {
    let model: AppModel
    @State private var title = ""
    @State private var pendingDelete: PersonalPractice?
    @State private var confirming = false
    private var profile: Profile? {
        if case .ready(let profile) = model.launch { return profile }
        return nil
    }
    var body: some View {
        List {
            if let profile {
                Section("New exercise · " + profile.selectedPath.title) {
                    TextField("A small action to practice", text: $title, axis: .vertical)
                    Text("Choose an appropriate, low-stakes action. You can stop or change your mind at any time.")
                        .typography(.caption)
                    Button("Save exercise") {
                        let text = title
                        Task {
                            if await model.addPersonalPractice(path: profile.selectedPath, title: text), title == text {
                                title = ""
                            }
                        }
                    }
                    .disabled(model.busy || title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || title.utf8.count > 512)
                    .frame(minHeight: Metrics.minTapTarget)
                }
                Section("Saved exercises") {
                    if profile.personalPractices.isEmpty {
                        Text("No personal exercises yet.").foregroundStyle(Palette.inkSecondary)
                    }
                    ForEach(profile.personalPractices.reversed()) { item in
                        VStack(alignment: .leading, spacing: Metrics.small) {
                            Text(item.title).typography(.cardTitle)
                            Text(item.path.title).typography(.caption)
                            if item.completedDay == nil {
                                Button("Mark complete") {
                                    Task { await model.completePersonalPractice(id: item.id) }
                                }
                                .buttonStyle(.borderless)
                                .frame(minHeight: Metrics.minTapTarget)
                            } else {
                                Label("Completed", systemImage: "checkmark.circle")
                            }
                            Button("Remove exercise", role: .destructive) {
                                pendingDelete = item
                                confirming = true
                            }
                            .buttonStyle(.borderless)
                            .frame(minHeight: Metrics.minTapTarget)
                        }
                        .disabled(model.busy)
                    }
                }
            }
        }
        .navigationTitle("Personal exercises")
        .brandPage()
        .confirmationDialog("Remove this exercise?", isPresented: $confirming, titleVisibility: .visible) {
            Button("Remove", role: .destructive) {
                if let id = pendingDelete?.id {
                    Task { await model.removePersonalPractice(id: id) }
                }
                pendingDelete = nil
            }
            Button("Cancel", role: .cancel) { pendingDelete = nil }
        }
    }
}

private extension SkillEase {
    var title: String {
        switch self {
        case .difficult: String(localized: "Difficult right now")
        case .manageable: String(localized: "Manageable")
        case .comfortable: String(localized: "Comfortable")
        }
    }
}

private struct SkillCheckInView: View {
    let model: AppModel
    @State private var ease: SkillEase?
    @State private var deleting: SkillCheckIn?
    @State private var confirming = false
    private var profile: Profile? {
        if case .ready(let profile) = model.launch { return profile }
        return nil
    }

    var body: some View {
        List {
            if let profile {
                Section(profile.selectedPath.title) {
                    Text("How does practicing this skill feel right now?")
                    Picker("Your experience", selection: $ease) {
                        Text("Choose if you want").tag(nil as SkillEase?)
                        ForEach(SkillEase.allCases, id: \.self) { item in
                            Text(item.title).tag(Optional(item))
                        }
                    }
                    Button("Save check-in") {
                        guard let selected = ease else { return }
                        Task {
                            if await model.recordSkillCheckIn(path: profile.selectedPath, ease: selected) {
                                ease = nil
                            }
                        }
                    }
                    .disabled(ease == nil || model.busy || !canRecord(profile))
                    .frame(minHeight: Metrics.minTapTarget)
                    Text(canRecord(profile) ? "You can edit today's answer or return after seven days. No right or wrong answer."
                         : "You can record another check-in seven days after the last one.")
                        .typography(.caption)
                }
                Section("Your previous answers") {
                    let records = profile.skillCheckIns.filter { $0.path == profile.selectedPath }.sorted { $0.day > $1.day }
                    if records.isEmpty {
                        Text("No check-ins yet.").foregroundStyle(Palette.inkSecondary)
                    }
                    ForEach(records) { item in
                        HStack {
                            VStack(alignment: .leading, spacing: Metrics.small) {
                                Text(item.ease.title)
                                Text(dayTitle(item.day)).typography(.caption)
                            }
                            Spacer()
                            Button(role: .destructive) {
                                deleting = item
                                confirming = true
                            } label: {
                                Image(systemName: "trash")
                                    .frame(minWidth: Metrics.minTapTarget, minHeight: Metrics.minTapTarget)
                                    .accessibilityLabel("Remove check-in")
                            }
                            .buttonStyle(.borderless)
                            .disabled(model.busy)
                        }
                    }
                }
            }
        }
        .navigationTitle("Skill check-in")
        .brandPage()
        .confirmationDialog("Remove this check-in?", isPresented: $confirming, titleVisibility: .visible) {
            Button("Remove", role: .destructive) {
                if let id = deleting?.id {
                    Task { await model.removeSkillCheckIn(id: id) }
                }
                deleting = nil
            }
            Button("Cancel", role: .cancel) { deleting = nil }
        }
    }

    private func canRecord(_ profile: Profile) -> Bool {
        guard let day = model.day(for: profile) else { return false }
        guard let last = profile.skillCheckIns.filter({ $0.path == profile.selectedPath }).map(\.day).max() else { return true }
        return day == last || day - last >= 7
    }

    private func dayTitle(_ day: Int) -> String {
        let formatter = DateFormatter()
        formatter.calendar = Calendar(identifier: .gregorian)
        formatter.timeZone = .gmt
        formatter.dateStyle = .medium
        return formatter.string(from: Date(timeIntervalSince1970: Double(day) * 86_400))
    }
}
