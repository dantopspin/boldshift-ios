import SwiftUI

extension Path {
    var title: String {
        switch self {
        case .social: "Social confidence"
        case .speaking: "Public speaking"
        case .assertiveness: "Assertiveness"
        }
    }
}
extension PracticeSituation {
    var title: String {
        switch self {
        case .conversation: "Starting a conversation"
        case .group: "Speaking in a group"
        case .call: "Making a phone call"
        case .presentation: "Giving a presentation"
        case .boundary: "Setting a boundary"
        case .interview: "Preparing for an interview"
        }
    }
}
extension StartingPreference {
    var title: String {
        switch self {
        case .gentle: "Tiny and gentle"
        case .standard: "Small but real"
        case .stretch: "A little stretch"
        }
    }
}
extension Variant {
    var title: String {
        switch self {
        case .standard: "Standard"
        case .gentle: "Gentle"
        case .alternative: "Alternative"
        }
    }
}

struct RootView: View {
    @Bindable var model: AppModel
    var body: some View {
        Group {
            switch model.launch {
            case .loading:
                ProgressView("Opening BoldShift")
            case .onboarding:
                OnboardingView(model: model)
            case .ready(let profile):
                MainView(model: model, profile: profile)
            case .failed:
                ContentUnavailableView {
                    Label("Unable to open progress", systemImage: "exclamationmark.triangle")
                } description: {
                    Text("Your saved file has not been reset. Try opening it again.")
                } actions: {
                    Button("Try again") { Task { await model.load() } }
                }
            }
        }
        .task {
            if case .loading = model.launch { await model.load() }
        }
        .alert("BoldShift", isPresented: Binding(get: { model.message != nil }, set: { if !$0 { model.message = nil } })) {
            Button("OK", role: .cancel) { model.message = nil }
        } message: {
            Text(model.message ?? "")
        }
    }
}

private enum SetupStep: Int { case goal, situation, difficulty }

struct OnboardingView: View {
    let model: AppModel
    @State private var step: SetupStep = .goal
    @State private var path: Path = .social
    @State private var situation: PracticeSituation?
    @State private var preference: StartingPreference = .standard

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: Metrics.large) {
                Text("BoldShift").font(Typography.cardTitle)
                ProgressView(value: Double(step.rawValue + 1), total: 3)
                question
                PrimaryButton(title: step == .difficulty ? "Start my climb" : "Continue", path: path, action: advance)
                if step != .goal {
                    Button("Back") { step = step == .difficulty ? .situation : .goal }
                        .frame(minHeight: Metrics.minTapTarget)
                }
                Text("BoldShift is skills practice, not therapy.").font(Typography.caption)
                    .foregroundStyle(Palette.inkSecondary)
            }
            .padding(Metrics.pageInset)
        }
        .foregroundStyle(Palette.ink)
        .background(Palette.ground.ignoresSafeArea())
        .tint(Palette.action(for: path))
        .disabled(model.busy)
    }

    @ViewBuilder private var question: some View {
        switch step {
        case .goal: goalQuestion
        case .situation: situationQuestion
        case .difficulty: difficultyQuestion
        }
    }

    private var goalQuestion: some View {
        VStack(alignment: .leading, spacing: Metrics.medium) {
            Text("Confidence is a skill. Train it.").font(Typography.display)
            Text("Choose the skill you want to practice. Small real-world steps, at your pace.").font(Typography.body)
            ForEach(Path.allCases, id: \.self) { item in
                option(item.title, selected: path == item) { path = item }
            }
        }
    }

    private var situationQuestion: some View {
        VStack(alignment: .leading, spacing: Metrics.medium) {
            Text("Which situation is difficult?").font(Typography.display)
            ForEach(PracticeSituation.allCases, id: \.self) { item in
                option(item.title, selected: situation == item) { situation = item }
            }
            option("Prefer not to answer", selected: situation == nil) { situation = nil }
        }
    }

    private var difficultyQuestion: some View {
        VStack(alignment: .leading, spacing: Metrics.medium) {
            Text("How should your first steps feel?").font(Typography.display)
            ForEach(StartingPreference.allCases, id: \.self) { item in
                option(item.title, selected: preference == item) { preference = item }
            }
        }
    }

    private func advance() {
        switch step {
        case .goal: step = .situation
        case .situation: step = .difficulty
        case .difficulty:
            Task { await model.finishOnboarding(path: path, situation: situation, preference: preference) }
        }
    }

    private func option(_ title: String, selected: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack {
                Text(title).font(Typography.body)
                Spacer()
                Image(systemName: selected ? "checkmark.circle.fill" : "circle").accessibilityHidden(true)
            }
            .padding(Metrics.medium)
            .frame(minHeight: Metrics.minTapTarget)
            .foregroundStyle(Palette.ink)
            .background(selected ? Palette.tint(for: path) : Palette.card, in: RoundedRectangle(cornerRadius: Metrics.buttonRadius))
        }
        .buttonStyle(PressableButtonStyle())
        .accessibilityAddTraits(selected ? AccessibilityTraits.isSelected : [])
    }
}

struct PrimaryButton: View {
    let title: String
    let path: Path
    let action: () -> Void
    @Environment(\.isEnabled) private var enabled
    var body: some View {
        Button(action: action) {
            Text(title)
                .font(Typography.button)
                .multilineTextAlignment(.center)
                .padding(Metrics.medium)
                .frame(maxWidth: .infinity, minHeight: Metrics.primaryHeight)
                .foregroundStyle(enabled ? Palette.onAction : Palette.inkSecondary)
                .background(enabled ? Palette.action(for: path) : Palette.cardMuted,
                            in: RoundedRectangle(cornerRadius: Metrics.buttonRadius))
        }
        .buttonStyle(PressableButtonStyle())
    }
}

private enum MainTab: Hashable { case climb, practice, growth, you }
struct MainView: View {
    let model: AppModel
    let profile: Profile
    @State private var tab: MainTab = .climb
    @AppStorage("hapticsEnabled") private var hapticsEnabled = true

    var body: some View {
        TabView(selection: $tab) {
            Tab("Climb", systemImage: "mountain.2", value: MainTab.climb) {
                ClimbView(model: model, profile: profile)
            }
            Tab("Practice", systemImage: "bolt", value: MainTab.practice) {
                PracticeView(preferred: profile.preferredSituation)
            }
            Tab("Growth", systemImage: "chart.bar", value: MainTab.growth) {
                GrowthView(model: model, profile: profile)
            }
            Tab("You", systemImage: "person.crop.circle", value: MainTab.you) {
                Form {
                    Section("Your paths") {
                        ForEach(Path.allCases, id: \.self) { path in
                            Button {
                                Task { await model.select(path) }
                            } label: {
                                HStack {
                                    Text(path.title)
                                    Spacer()
                                    Text("\(profile.progress(for: path).completedCount) of 60")
                                    if path == profile.selectedPath {
                                        Image(systemName: "checkmark").accessibilityLabel("Selected")
                                    }
                                }
                            }
                            .disabled(model.busy)
                        }
                    }
                    Section("Preferences") {
                        Toggle("Haptics", isOn: $hapticsEnabled)
                        Text("Daily boundary: \(profile.timezoneID)")
                    }
                    Section("About") { Text("BoldShift is communication skills practice, not therapy.") }
                }
            }
        }
        .tint(Palette.action(for: profile.selectedPath))
        .environment(\.hapticsEnabled, hapticsEnabled)
    }
}
