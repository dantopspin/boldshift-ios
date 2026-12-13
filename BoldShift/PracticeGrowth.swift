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
