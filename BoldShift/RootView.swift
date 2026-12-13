import SwiftUI
import UniformTypeIdentifiers

extension Path {
    var summary: String {
        switch self {
        case .social: "Practice everyday conversations and connecting with other people."
        case .speaking: "Practice expressing ideas clearly in your own communication style."
        case .assertiveness: "Practice respectful requests, preferences and boundaries."
        }
    }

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
                RecoveryView(model: model)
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
                Text("BoldShift").typography(.cardTitle)
                ProgressView(value: Double(step.rawValue + 1), total: 3)
                question
                PrimaryButton(title: step == .difficulty ? "Start my climb" : "Continue", path: path, action: advance)
                if step != .goal {
                    Button("Back") { step = step == .difficulty ? .situation : .goal }
                        .frame(minHeight: Metrics.minTapTarget)
                }
                Text("BoldShift is skills practice, not therapy.").typography(.caption)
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
            Text("Confidence is a skill. Train it.").typography(.display)
            Text("Choose the skill you want to practice. Small real-world steps, at your pace.").typography(.body)
            ForEach(Path.allCases, id: \.self) { item in
                option(item.title, selected: path == item) { path = item }
                Text(item.summary).typography(.caption).foregroundStyle(Palette.inkSecondary)
            }
            PathPreview(path: path, curriculum: model.curriculum)
        }
    }

    private var situationQuestion: some View {
        VStack(alignment: .leading, spacing: Metrics.medium) {
            Text("Which situation is difficult?").typography(.display)
            ForEach(PracticeSituation.allCases, id: \.self) { item in
                option(item.title, selected: situation == item) { situation = item }
            }
            option("Prefer not to answer", selected: situation == nil) { situation = nil }
        }
    }

    private var difficultyQuestion: some View {
        VStack(alignment: .leading, spacing: Metrics.medium) {
            Text("How should your first steps feel?").typography(.display)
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
                Text(title).typography(.body)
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
                .typography(.button)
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
    @State private var showingPro = false
    @AppStorage("hapticsEnabled") private var hapticsEnabled = true

    var body: some View {
        TabView(selection: $tab) {
            Tab("Climb", systemImage: "mountain.2", value: MainTab.climb) {
                ClimbView(model: model, profile: profile)
            }
            Tab("Practice", systemImage: "bolt", value: MainTab.practice) {
                PracticeView(model: model, preferred: profile.preferredSituation)
            }
            Tab("Growth", systemImage: "chart.bar", value: MainTab.growth) {
                GrowthView(model: model, profile: profile)
            }
            Tab("You", systemImage: "person.crop.circle", value: MainTab.you) {
                NavigationStack {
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
                    Section("BoldShift Pro") {
                        Button("Plans and purchases") { showingPro = true }
                            .frame(minHeight: Metrics.minTapTarget)
                    }
                    Section("Preferences") {
                        Toggle("Haptics", isOn: $hapticsEnabled)
                        NavigationLink("Reminders") { ReminderSettingsView() }
                        Text("Daily boundary: \(profile.timezoneID)")
                    }
                    PrivacySettings()
                    Section("Your data") {
                        NavigationLink("Backup and restore") { BackupView(model: model) }
                        NavigationLink("Recovery copies") { RecoveryCopiesView(model: model) }
                    }
                    Section("About") { Text("BoldShift is communication skills practice, not therapy.") }
                }
                .navigationTitle("You")
                }
            }
        }
        .tint(Palette.action(for: profile.selectedPath))
        .environment(\.hapticsEnabled, hapticsEnabled)
        .sheet(isPresented: $showingPro) { ProView(purchases: model.purchases, path: profile.selectedPath) }
    }
}

private struct BackupDocument: FileDocument {
    static var readableContentTypes: [UTType] { [.json] }
    let data: Data
    init(data: Data) { self.data = data }
    init(configuration: ReadConfiguration) throws {
        guard let bytes = configuration.file.regularFileContents else { throw JourneyError.invalidState }
        data = bytes
    }
    func fileWrapper(configuration: WriteConfiguration) throws -> FileWrapper {
        FileWrapper(regularFileWithContents: data)
    }
}

private struct BackupView: View {
    let model: AppModel
    private enum Flow { case idle, preparing, exporting, importing, confirming, restoring }
    @State private var flow: Flow = .idle
    @State private var document: BackupDocument?
    @State private var pendingData: Data?
    @State private var pendingCount = 0
    @State private var status: String?
    private func binding(_ value: Flow) -> Binding<Bool> {
        Binding(get: { flow == value }, set: { shown in
            if !shown && flow == value { flow = .idle }
        })
    }

    var body: some View {
        Form {
            Section("Export") {
                Text("Backups include your progress and personal reflections. Exported files are not encrypted by BoldShift. Keep them somewhere private.")
                    .typography(.body)
                Button("Export backup") {
                    flow = .preparing
                    Task {
                        do {
                            document = BackupDocument(data: try await model.exportBackup())
                            flow = .exporting
                        } catch {
                            flow = .idle
                            status = "Could not prepare a backup."
                        }
                    }
                }.frame(minHeight: Metrics.minTapTarget)
            }
            Section("Restore") {
                Text("Restoring replaces current progress. Export a copy first if you want to keep it.")
                    .typography(.body)
                Button("Choose backup file") { flow = .importing }
                    .frame(minHeight: Metrics.minTapTarget)
            }
            if let status { Text(status).typography(.caption) }
        }
        .disabled(flow != .idle || model.busy)
        .navigationTitle("Backup and restore")
        .fileExporter(isPresented: binding(.exporting), document: document, contentType: .json, defaultFilename: "BoldShift-backup") { result in
            document = nil
            flow = .idle
            switch result {
            case .success: status = "Backup exported."
            case .failure: status = "Backup export did not complete."
            }
        }
        .fileImporter(isPresented: binding(.importing), allowedContentTypes: [.json]) { result in
            flow = .idle
            guard case .success(let url) = result else { return }
            let scoped = url.startAccessingSecurityScopedResource()
            defer { if scoped { url.stopAccessingSecurityScopedResource() } }
            do {
                let size = try url.resourceValues(forKeys: [.fileSizeKey]).fileSize
                guard let size, size <= 8 * 1024 * 1024 else { throw JourneyError.invalidState }
                let data = try Data(contentsOf: url)
                guard let curriculum = model.curriculum else { throw JourneyError.invalidState }
                let profile = try ProgressStore.validateBackup(data, curriculum: curriculum)
                pendingCount = Path.allCases.reduce(0) { $0 + profile.progress(for: $1).completedCount }
                pendingData = data
                flow = .confirming
            } catch {
                status = "This file is not a valid supported BoldShift backup."
            }
        }
        .confirmationDialog("Replace current progress?", isPresented: binding(.confirming), titleVisibility: .visible) {
            Button("Replace progress", role: .destructive) {
                guard let data = pendingData else { return }
                pendingData = nil
                flow = .restoring
                Task {
                    let restored = await model.restoreBackup(data)
                    status = restored ? "Backup restored." : "Restore did not complete."
                    flow = .idle
                }
            }
            Button("Cancel", role: .cancel) { pendingData = nil; flow = .idle }
        } message: {
            Text("This backup contains \(pendingCount) completed steps. It will replace your current progress and reflections.")
        }
    }
}

private struct PathPreview: View {
    let path: Path
    let curriculum: Curriculum?
    var body: some View {
        VStack(alignment: .leading, spacing: Metrics.medium) {
            Text("Your first steps").typography(.cardTitle)
            ForEach(Array((curriculum?.ordered(path) ?? []).prefix(3)), id: \.id) { item in
                Label(item.title, systemImage: "circle")
                    .typography(.body)
            }
            Text("60 steps · 8 camps · 1 summit. Go at your own pace; seven steps are free.")
                .typography(.caption)
                .foregroundStyle(Palette.inkSecondary)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(Metrics.cardPadding)
        .background(Palette.card, in: RoundedRectangle(cornerRadius: Metrics.cardRadius))
    }
}

private struct RecoveryView: View {
    let model: AppModel
    @State private var importing = false
    @State private var candidate: Data?
    @State private var confirm = false
    @State private var completed = 0
    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: Metrics.large) {
                Label("Unable to open progress", systemImage: "exclamationmark.triangle")
                    .typography(.title)
                Text("Your saved file has not been reset. If your device was locked, unlock it and try again.")
                Button("Try again") { Task { await model.load() } }
                    .frame(minHeight: Metrics.minTapTarget)
                if model.curriculum != nil {
                    Text("If you have a BoldShift backup, you can choose it. Recovery keeps a private copy of the unreadable original before replacing it.")
                    Button("Choose backup") { importing = true }
                        .frame(minHeight: Metrics.minTapTarget)
                }
            }
            .padding(Metrics.pageInset)
        }
        .disabled(model.busy)
        .fileImporter(isPresented: $importing, allowedContentTypes: [.json]) { result in
            guard case .success(let url) = result, let curriculum = model.curriculum else { return }
            let scoped = url.startAccessingSecurityScopedResource()
            defer { if scoped { url.stopAccessingSecurityScopedResource() } }
            do {
                let size = try url.resourceValues(forKeys: [.fileSizeKey]).fileSize
                guard let size, size <= 8 * 1024 * 1024 else { throw JourneyError.invalidState }
                let data = try Data(contentsOf: url)
                let profile = try ProgressStore.validateBackup(data, curriculum: curriculum)
                completed = Path.allCases.reduce(0) { $0 + profile.progress(for: $1).completedCount }
                candidate = data
                confirm = true
            } catch {
                model.message = "This is not a valid supported BoldShift backup."
            }
        }
        .confirmationDialog("Recover from this backup?", isPresented: $confirm, titleVisibility: .visible) {
            Button("Recover progress") {
                guard let data = candidate else { return }
                candidate = nil
                Task { _ = await model.recover(data) }
            }
            Button("Cancel", role: .cancel) { candidate = nil }
        } message: {
            Text("This backup has \(completed) completed steps. The original unreadable file will be retained privately.")
        }
    }
}

private struct RecoveryCopiesView: View {
    let model: AppModel
    @State private var files: [RetainedRecoveryFile] = []
    @State private var pending: RetainedRecoveryFile?
    @State private var confirming = false
    @State private var loading = true
    @State private var failed = false

    var body: some View {
        List {
            Section {
                Text("Unreadable originals are retained during recovery. They may contain personal information. Removing a copy does not affect your current progress.")
                    .typography(.body)
            }
            Section("Retained copies") {
                if loading {
                    ProgressView()
                } else if failed {
                    Text("Could not read recovery copies.")
                    Button("Try again") { Task { await refresh() } }
                } else if files.isEmpty {
                    Text("No recovery copies are stored.")
                } else {
                    ForEach(files) { file in
                        HStack {
                            VStack(alignment: .leading, spacing: Metrics.small) {
                                Text("Recovery copy")
                                if let date = file.modifiedAt {
                                    Text(date.formatted(date: .abbreviated, time: .shortened))
                                        .typography(.caption)
                                }
                                Text(ByteCountFormatter.string(fromByteCount: Int64(file.byteCount), countStyle: .file))
                                    .typography(.caption)
                            }
                            Spacer()
                            Button(role: .destructive) {
                                pending = file
                                confirming = true
                            } label: {
                                Image(systemName: "trash")
                                    .frame(minWidth: Metrics.minTapTarget, minHeight: Metrics.minTapTarget)
                                    .accessibilityLabel("Delete recovery copy")
                            }
                            .buttonStyle(.borderless)
                            .disabled(model.busy)
                        }
                    }
                }
            }
        }
        .navigationTitle("Recovery copies")
        .task { await refresh() }
        .confirmationDialog("Permanently delete this recovery copy?", isPresented: $confirming, titleVisibility: .visible) {
            Button("Delete copy", role: .destructive) {
                guard let id = pending?.id else { return }
                pending = nil
                Task {
                    do {
                        try await model.removeRetainedRecoveryFile(id: id)
                        await refresh()
                    } catch {
                        model.message = "Could not delete the recovery copy."
                    }
                }
            }
            Button("Cancel", role: .cancel) { pending = nil }
        } message: {
            Text("Your active progress and other recovery copies will not be changed.")
        }
    }

    private func refresh() async {
        loading = true
        defer { loading = false }
        do {
            files = try await model.retainedRecoveryFiles()
            failed = false
        } catch {
            failed = true
        }
    }
}
