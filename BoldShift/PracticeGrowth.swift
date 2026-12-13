import SwiftUI

struct PracticeView: View {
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
            Text(opening(situation)).font(Typography.body)
            Text("Practice privately, in your own words. You do not have to act until it is safe and appropriate.")
                .font(Typography.caption)
            Button("Try a response") { rehearsalStep = .respond }
                .frame(minHeight: Metrics.minTapTarget)
        case .respond:
            Text(prompt(situation)).font(Typography.cardTitle)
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

struct GrowthView: View {
    let model: AppModel
    let profile: Profile
    @State private var reflection: ReflectionTarget?
    var body: some View {
        NavigationStack {
            List {
                Section("Practice calendar") {
                    PracticeCalendar(model: model, profile: profile)
                }
                ForEach(Path.allCases, id: \.self) { path in
                    Section(path.title) {
                        let progress = profile.progress(for: path)
                        Text("\(progress.completedCount) of 60 steps completed")
                        ForEach(progress.completions.reversed(), id: \.challengeID) { item in
                            Button {
                                reflection = ReflectionTarget(path: path, completion: item)
                            } label: {
                                VStack(alignment: .leading, spacing: Metrics.small) {
                                    Text(model.curriculum?.ordered(path).first(where: { $0.id == item.challengeID })?.title ?? "Completed step")
                                    Text(item.variant.title).font(Typography.caption).foregroundStyle(Palette.inkSecondary)
                                    Text(item.reflection == nil ? "Add reflection" : "View or edit reflection")
                                        .font(Typography.caption)
                                }
                                .frame(minHeight: Metrics.minTapTarget, alignment: .leading)
                            }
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
}

private struct ReflectionEditor: View {
    let model: AppModel
    let target: ReflectionTarget
    @Environment(\.dismiss) private var dismiss
    @State private var note: String
    @State private var saving = false
    init(model: AppModel, target: ReflectionTarget) {
        self.model = model
        self.target = target
        _note = State(initialValue: target.completion.reflection ?? "")
    }
    var body: some View {
        NavigationStack {
            Form {
                Section("What did you notice?") {
                    TextEditor(text: $note)
                        .frame(minHeight: Metrics.primaryHeight * 3)
                        .accessibilityLabel("Private reflection")
                    Text("Optional. Saved on this device. Leave blank to remove the reflection.")
                        .font(Typography.caption)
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
                            let saved = await model.reflect(path: target.path, id: target.completion.challengeID, note: note)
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
            Text(profile.selectedPath.title).font(Typography.cardTitle)
            Text("\(days.filter(\.completed).count) of the last 28 days practiced")
                .font(Typography.body)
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
                    .font(Typography.caption)
                    .foregroundStyle(Palette.inkSecondary)
            }
        }
        .padding(.vertical, Metrics.small)
        .foregroundStyle(Palette.ink)
    }

    private func cell(_ day: PracticeDay, today: Int) -> some View {
        VStack(spacing: Metrics.small) {
            Text(dayNumber(day)).font(Typography.caption)
            Image(systemName: day.completed ? "checkmark" : "circle")
                .font(Typography.caption)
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
