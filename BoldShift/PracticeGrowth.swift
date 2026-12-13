import SwiftUI

struct PracticeView: View {
    let model: AppModel
    let preferred: PracticeSituation?
    @State private var selected: PracticeSituation?
    @State private var rehearsalStep: RehearsalStep = .prepare
    private enum RehearsalStep { case prepare, respond, reflect }
    private var ordered: [PracticeSituation] {
        PracticeSituation.allCases.sorted { lhs, rhs in lhs == preferred && rhs != preferred }
    }
    var body: some View {
        NavigationStack {
            List {
                Section("Your practice") {
                    NavigationLink {
                        PersonalPracticeView(model: model)
                    } label: {
                        HStack {
                            BrandGlyph(kind: .practice)
                            Text("Personal exercises")
                        }
                    }
                    Text("Create small, safe exercises that fit your own circumstances. These do not affect your climb.")
                        .typography(.caption)
                }
                Section("Prepare for a real situation") {
                    ForEach(ordered, id: \.self) { item in
                        Button(item.title) { selected = item; rehearsalStep = .prepare }
                            .frame(minHeight: Metrics.minTapTarget)
                    }
                }
                if let situation = selected {
                    Section("Try this") {
                        rehearsal(situation)
                    }
                }
            }
            .navigationTitle("Practice")
        }
    }
    @ViewBuilder private func rehearsal(_ situation: PracticeSituation) -> some View {
        switch rehearsalStep {
        case .prepare:
            Text(opening(situation)).typography(.body)
            Text("Practice privately, in your own words. You do not have to act until it is safe and appropriate.")
                .typography(.caption)
            Button("Try a response") { rehearsalStep = .respond }
                .frame(minHeight: Metrics.minTapTarget)
        case .respond:
            Text(prompt(situation)).typography(.cardTitle)
            Text("Take a moment to respond out loud, silently or in your usual communication method.")
            Button("Review my response") { rehearsalStep = .reflect }
                .frame(minHeight: Metrics.minTapTarget)
        case .reflect:
            Text("Did you express your main point clearly? It is fine to pause, ask for time or stop.")
            Button("Practice again") { rehearsalStep = .prepare }
                .frame(minHeight: Metrics.minTapTarget)
            Button("Done practicing") { selected = nil }
                .frame(minHeight: Metrics.minTapTarget)
        }
        if rehearsalStep != .reflect {
            Button("End practice") { selected = nil }
                .frame(minHeight: Metrics.minTapTarget)
        }
    }

    private func prompt(_ situation: PracticeSituation) -> String {
        switch situation {
        case .conversation: "Pip: Pretty good, thanks. What about you?"
        case .group: "Pip: What do you think we should do?"
        case .call: "Pip: Hello, how can I help?"
        case .presentation: "Pip: What is the one thing you want us to remember?"
        case .boundary: "Pip: Could you do it another day instead?"
        case .interview: "Pip: Can you give me an example?"
        }
    }

    private func opening(_ situation: PracticeSituation) -> String {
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
private struct ReflectionTarget: Identifiable {
    let path: Path
    let completion: Completion
    var id: Int { completion.challengeID }
}

private extension ReflectionMood {
    var title: String {
        switch self {
        case .positive: "Positive"
        case .calm: "Calm"
        case .mixed: "Mixed"
        case .difficult: "Difficult"
        }
    }
}

struct GrowthView: View {
    let model: AppModel
    let profile: Profile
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
        NavigationStack {
            List {
                Section("Practice calendar") {
                    PracticeCalendar(model: model, profile: profile)
                }
                Section("Milestones") {
                    MilestoneSummary(profile: profile)
                }
                Section("Skill check-in") {
                    NavigationLink("How does this skill feel?") {
                        SkillCheckInView(model: model)
                    }
                    Text("Optional self-report, not a confidence score. Check in at your own pace.")
                        .typography(.caption)
                }
                journalFilters
                ForEach(months) { month in
                    Section(monthTitle(month.date)) {
                        ForEach(month.entries) { item in
                            Button { reflection = item } label: { entryRow(item) }
                                .buttonStyle(PressableButtonStyle())
                        }
                    }
                }
            }
            .navigationTitle("Growth")
            .sheet(item: $reflection) { target in
                ReflectionEditor(model: model, target: target)
            }
        }
    }

    private var journalFilters: some View {
    Section("Journal") {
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
        if months.isEmpty {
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

private struct ReflectionEditor: View {
    let model: AppModel
    let target: ReflectionTarget
    @Environment(\.dismiss) private var dismiss
    @State private var note: String
    @State private var mood: ReflectionMood?
    @State private var saving = false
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
            .navigationTitle("Reflection")
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }.disabled(saving)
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
            .interactiveDismissDisabled(saving)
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
            Text(profile.selectedPath.title).typography(.cardTitle)
            Text("\(days.filter(\.completed).count) of the last 28 days practiced")
                .typography(.body)
            if dynamicTypeSize.isAccessibilitySize {
                VStack(alignment: .leading, spacing: Metrics.small) {
                    ForEach(days.reversed()) { day in
                        Label(dayLabel(day, today: today), systemImage: day.completed ? "checkmark.circle.fill" : "circle")
                    }
                }
            } else {
                LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: Metrics.small), count: 7), spacing: Metrics.small) {
                    ForEach(days) { day in
                        cell(day, today: today)
                    }
                }
                Text("Oldest to newest. Checkmarks show completed practice.")
                    .typography(.caption)
                    .foregroundStyle(Palette.inkSecondary)
            }
        }
        .padding(.vertical, Metrics.small)
        .foregroundStyle(Palette.ink)
    }

    private func cell(_ day: PracticeDay, today: Int) -> some View {
        VStack(spacing: Metrics.small) {
            Text(dayNumber(day)).typography(.caption)
            Image(systemName: day.completed ? "checkmark" : "circle")
                .typography(.caption)
        }
        .frame(maxWidth: .infinity, minHeight: Metrics.minTapTarget)
        .foregroundStyle(day.completed ? Palette.onAction : Palette.inkSecondary)
        .background(day.completed ? Palette.action(for: profile.selectedPath) : Palette.cardMuted,
                    in: RoundedRectangle(cornerRadius: Metrics.small))
        .overlay {
            if day.ordinal == today {
                RoundedRectangle(cornerRadius: Metrics.small)
                    .strokeBorder(Palette.ink, lineWidth: 1)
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
        case .difficult: "Difficult right now"
        case .manageable: "Manageable"
        case .comfortable: "Comfortable"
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
