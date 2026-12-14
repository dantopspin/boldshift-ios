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
                    ProgressView(value: Double(step.rawValue + 1), total: 3)
                        .accessibilityLabel("Rehearsal progress")
                        .accessibilityValue("Part \(step.rawValue + 1) of 3")
                        .id("rehearsal-top")
                    BrandGlyph(kind: .spark, size: Metrics.practicePip)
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
                Button(step == .reflect ? "Practice again" : "End practice") {
                    if step == .reflect { move(.prepare) } else { dismiss() }
                }
                .frame(minHeight: Metrics.minTapTarget)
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

struct GrowthView: View {
    let model: AppModel
    let profile: Profile
    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: Metrics.large) {
                    ScreenTitle("Growth", subtitle: profile.selectedPath.title)
                    MilestoneSummary(profile: profile)
                        .padding(Metrics.cardPadding)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .background(Palette.card, in: RoundedRectangle(cornerRadius: Metrics.cardRadius))
                    VStack(alignment: .leading, spacing: Metrics.medium) {
                        Text("Practice calendar").typography(.title).accessibilityAddTraits(.isHeader)
                        PracticeCalendar(model: model, profile: profile)
                    }
                    .padding(Metrics.cardPadding)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(Palette.card, in: RoundedRectangle(cornerRadius: Metrics.cardRadius))
                    NavigationLink {
                        JournalView(model: model)
                    } label: {
                        destination("Journal", detail: "Reflections and completed steps across all paths.",
                                    symbol: "book.closed")
                    }
                    .buttonStyle(PressableButtonStyle())
                    NavigationLink {
                        SkillCheckInView(model: model)
                    } label: {
                        destination("Skill check-in", detail: "Notice how practice feels. No score.",
                                    symbol: "waveform.path")
                    }
                    .buttonStyle(PressableButtonStyle())
                }
                .padding(Metrics.pageInset)
            }
            .foregroundStyle(Palette.ink)
            .background(Palette.ground.ignoresSafeArea())
            .toolbar(.hidden, for: .navigationBar)
        }
    }

    private func destination(_ title: String, detail: String, symbol: String) -> some View {
        HStack(spacing: Metrics.medium) {
            Image(systemName: symbol).accessibilityHidden(true)
                .frame(minWidth: Metrics.brandGlyph)
            VStack(alignment: .leading, spacing: Metrics.small) {
                Text(title).typography(.cardTitle)
                Text(detail).typography(.caption).foregroundStyle(Palette.inkSecondary)
            }
            Spacer()
            Image(systemName: "chevron.right").accessibilityHidden(true)
        }
        .padding(Metrics.cardPadding)
        .frame(minHeight: Metrics.minTapTarget)
        .background(Palette.card, in: RoundedRectangle(cornerRadius: Metrics.cardRadius))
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

private struct MilestoneSummary: View {
    let profile: Profile
    private var progress: PathProgress { profile.progress(for: profile.selectedPath) }
    var body: some View {
        VStack(alignment: .leading, spacing: Metrics.medium) {
            Text(profile.selectedPath.title).typography(.cardTitle)
            Label("\(progress.camps.filter { $0.reached && !$0.isSummit }.count) of 8 camps reached", systemImage: "tent")
            ProgressView(value: Double(progress.completedCount), total: 60)
            Text("\(progress.completedCount) of 60 steps completed")
                .typography(.caption).foregroundStyle(Palette.inkSecondary)
            if progress.reachedHalfway { Label("Halfway reached", systemImage: "star.fill") }
            if progress.reachedSummit { Label("Summit reached", systemImage: "flag.checkered") }
            if progress.completedCount > 0 {
                NavigationLink {
                    CampPosterView(completedCount: progress.completedCount)
                } label: {
                    Label("Preview progress poster", systemImage: "square.and.arrow.up")
                        .frame(minHeight: Metrics.minTapTarget)
                }
            }
        }
        .foregroundStyle(Palette.ink)
    }
}

struct ReflectionEditor: View {
    let model: AppModel
    let target: ReflectionTarget
    @Environment(\.dismiss) private var dismiss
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
                    Text("Optional. Saved on this device. Leave blank to remove the reflection.")
                        .typography(.caption)
                }
            }
            .disabled(saving)
            .navigationTitle("Reflection")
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
                            if saved { dismiss() }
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

private struct PracticeCalendar: View {
    let model: AppModel
    let profile: Profile
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    var body: some View {
        TimelineView(.periodic(from: .now, by: 60)) { context in
            if let today = model.day(for: profile, date: context.date) {
                let days = profile.progress(for: profile.selectedPath).recentActivity(endingAt: today)
                if !days.isEmpty {
                    calendar(days, today: today)
                }
            }
        }
    }

    private func calendar(_ days: [PracticeDay], today: Int) -> some View {
        VStack(alignment: .leading, spacing: Metrics.medium) {
            Text(days.filter(\.completed).count == 1 ? "1 day practised in the last 4 weeks · each one gets a spark"
                 : "\(days.filter(\.completed).count) days practised in the last 4 weeks · each one gets a spark")
                .typography(.caption)
                .foregroundStyle(Palette.inkSecondary)
            if dynamicTypeSize.isAccessibilitySize {
                VStack(alignment: .leading, spacing: Metrics.small) {
                    ForEach(days.reversed()) { day in
                        Label(dayLabel(day, today: today), systemImage: day.completed ? "checkmark.circle.fill" : "circle")
                    }
                }
            } else {
                LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: Metrics.tight), count: 7), spacing: Metrics.tight) {
                    ForEach(Array(weekdaySymbols.enumerated()), id: \.offset) { _, symbol in
                        Text(symbol).typography(.caption).foregroundStyle(Palette.inkSecondary)
                            .frame(maxWidth: .infinity).accessibilityHidden(true)
                    }
                    ForEach(0..<leadingBlanks(days), id: \.self) { _ in Color.clear.frame(height: 1) }
                    ForEach(days) { day in
                        cell(day, today: today)
                    }
                }
            }
        }
        .padding(.vertical, Metrics.small)
        .foregroundStyle(Palette.ink)
    }

    /// Weekday initials starting on the user's first weekday, so columns line up with real weeks.
    private var weekdaySymbols: [String] {
        let calendar = Calendar.current
        let symbols = calendar.veryShortStandaloneWeekdaySymbols
        let first = calendar.firstWeekday - 1
        return Array(symbols[first...] + symbols[..<first])
    }

    private func leadingBlanks(_ days: [PracticeDay]) -> Int {
        guard let first = days.first else { return 0 }
        var gmt = Calendar(identifier: .gregorian)
        gmt.timeZone = .gmt
        let weekday = gmt.component(.weekday, from: calendarDate(first))
        return (weekday - Calendar.current.firstWeekday + 7) % 7
    }

    private func cell(_ day: PracticeDay, today: Int) -> some View {
        let path = profile.selectedPath
        let isToday = day.ordinal == today
        return VStack(spacing: 1) {
            Text(dayNumber(day)).typography(.caption)
            BrandGlyph(kind: .spark, size: 11)
                .opacity(day.completed ? 1 : 0)
        }
        .frame(maxWidth: .infinity, minHeight: Metrics.minTapTarget)
        .foregroundStyle(day.completed || isToday ? Palette.action(for: path) : Palette.inkSecondary)
        .background(day.completed ? Palette.tint(for: path) : .clear, in: RoundedRectangle(cornerRadius: Metrics.iconTileRadius))
        .overlay {
            if isToday {
                RoundedRectangle(cornerRadius: Metrics.iconTileRadius)
                    .strokeBorder(Palette.fill(for: path), lineWidth: 2)
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(dayLabel(day, today: today))
    }

    private func calendarDate(_ day: PracticeDay) -> Date {
        // The ordinal is a civil date, not the actual completion instant.
        Date(timeIntervalSince1970: Double(day.ordinal) * 86_400)
    }

    private func dayNumber(_ day: PracticeDay) -> String {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = .gmt
        return String(calendar.component(.day, from: calendarDate(day)))
    }

    private func dayLabel(_ day: PracticeDay, today: Int) -> String {
        let formatter = DateFormatter()
        formatter.calendar = Calendar(identifier: .gregorian)
        formatter.timeZone = .gmt
        formatter.dateStyle = .medium
        let date = formatter.string(from: calendarDate(day))
        let status = day.completed ? "Practice completed" : "No completed step"
        return day.ordinal == today ? "Today, \(date), \(status)" : "\(date), \(status)"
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
