import SwiftUI

struct PracticeView: View {
    let preferred: PracticeSituation?
    @State private var selected: PracticeSituation?
    private var ordered: [PracticeSituation] {
        PracticeSituation.allCases.sorted { lhs, rhs in lhs == preferred && rhs != preferred }
    }
    var body: some View {
        NavigationStack {
            List {
                Section("Prepare for a real situation") {
                    ForEach(ordered, id: \.self) { item in
                        Button(item.title) { selected = item }
                            .frame(minHeight: Metrics.minTapTarget)
                    }
                }
                if let situation = selected {
                    Section("Try this") {
                        Text(opening(situation)).font(Typography.body)
                        Text("Practice privately in your own words. You don't have to act until the situation is safe and appropriate.")
                            .font(Typography.caption)
                        Button("Done practicing") { selected = nil }
                            .frame(minHeight: Metrics.minTapTarget)
                    }
                }
            }
            .navigationTitle("Practice")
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
struct GrowthView: View {
    let model: AppModel
    let profile: Profile
    var body: some View {
        NavigationStack {
            List {
                ForEach(Path.allCases, id: \.self) { path in
                    Section(path.title) {
                        let progress = profile.progress(for: path)
                        Text("\(progress.completedCount) of 60 steps completed")
                        ForEach(progress.completions.reversed(), id: \.challengeID) { item in
                            VStack(alignment: .leading, spacing: Metrics.small) {
                                Text(model.curriculum?.ordered(path).first(where: { $0.id == item.challengeID })?.title ?? "Completed step")
                                Text(item.variant.title).font(Typography.caption).foregroundStyle(Palette.inkSecondary)
                            }
                        }
                    }
                }
            }
            .navigationTitle("Growth")
        }
    }
}
