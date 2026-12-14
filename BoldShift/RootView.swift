import SwiftUI
import UniformTypeIdentifiers

extension Path {
    var summary: String {
        switch self {
        case .social: String(localized: "Practice everyday conversations and connecting with other people.")
        case .speaking: String(localized: "Practice expressing ideas clearly in your own communication style.")
        case .assertiveness: String(localized: "Practice respectful requests, preferences and boundaries.")
        }
    }

    var title: String {
        switch self {
        case .social: String(localized: "Social confidence")
        case .speaking: String(localized: "Public speaking")
        case .assertiveness: String(localized: "Assertiveness")
        }
    }
}
extension PracticeSituation {
    var title: String {
        switch self {
        case .conversation: String(localized: "Starting a conversation")
        case .group: String(localized: "Speaking in a group")
        case .call: String(localized: "Making a phone call")
        case .presentation: String(localized: "Giving a presentation")
        case .boundary: String(localized: "Setting a boundary")
        case .interview: String(localized: "Preparing for an interview")
        }
    }
}
extension StartingPreference {
    var title: String {
        switch self {
        case .gentle: String(localized: "Tiny and gentle")
        case .standard: String(localized: "Small but real")
        case .stretch: String(localized: "A little stretch")
        }
    }
}
extension Variant {
    var title: String {
        switch self {
        case .standard: String(localized: "Standard")
        case .gentle: String(localized: "Gentle")
        case .alternative: String(localized: "Alternative")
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

private enum SetupStep: Int { case welcome, goal, situation, difficulty }

struct OnboardingView: View {
    let model: AppModel
    @State private var step: SetupStep = .welcome
    @State private var importingBackup = false
    private struct BackupCandidate {
        let data: Data
        let completed: Int
    }
    @State private var setupBackup: BackupCandidate?
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @AccessibilityFocusState private var questionFocused: Bool
    @State private var path: Path = .social
    @State private var situation: PracticeSituation?
    @State private var preference: StartingPreference = .standard

    var body: some View {
        ScrollViewReader { proxy in
            ScrollView {
                VStack(alignment: .leading, spacing: Metrics.large) {
                    Text("BoldShift").typography(.cardTitle)
                        .id("setup-top")
                    if step != .welcome {
                        ProgressView(value: Double(step.rawValue), total: 3)
                            .accessibilityLabel("Setup progress")
                            .accessibilityValue("Question \(step.rawValue) of 3")
                    }
                    question
                        .id(step)
                        .transition(.opacity)
                }
                .padding(Metrics.pageInset)
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            .onChange(of: step) { _, _ in
                // One navigation transaction, no delayed callbacks or page-controller overlap.
                proxy.scrollTo("setup-top", anchor: .top)
                questionFocused = true
            }
        }
        .safeAreaInset(edge: .bottom, spacing: 0) {
            footer
        }
        .foregroundStyle(Palette.ink)
        .background(Palette.ground.ignoresSafeArea())
        .tint(Palette.action(for: path))
        .disabled(model.busy)
        .fileImporter(isPresented: $importingBackup, allowedContentTypes: [.json]) { result in
            guard case .success(let url) = result, let curriculum = model.curriculum else { return }
            let scoped = url.startAccessingSecurityScopedResource()
            defer { if scoped { url.stopAccessingSecurityScopedResource() } }
            do {
                let data = try ProgressStore.readBackup(at: url)
                let profile = try ProgressStore.validateBackup(data, curriculum: curriculum)
                let count = Path.allCases.reduce(0) { $0 + profile.progress(for: $1).completedCount }
                setupBackup = BackupCandidate(data: data, completed: count)
            } catch {
                model.message = String(localized: "This file is not a valid supported BoldShift backup.")
            }
        }
        .confirmationDialog("Restore your backup?", isPresented: Binding(get: { setupBackup != nil }, set: { if !$0 { setupBackup = nil } }), titleVisibility: .visible, presenting: setupBackup) { candidate in
            Button("Restore progress") {
                setupBackup = nil
                Task { _ = await model.importOnboardingBackup(candidate.data) }
            }
            Button("Cancel", role: .cancel) { setupBackup = nil }
        } message: { candidate in
            Text("This backup contains \(candidate.completed) completed steps. Restore it instead of starting a new climb.")
        }
    }

    private var footer: some View {
        VStack(spacing: Metrics.small) {
            PrimaryButton(title: step == .welcome ? String(localized: "Get started") : step == .difficulty ? String(localized: "Start my climb") : String(localized: "Continue"),
                          path: path, action: advance)
            if step == .welcome {
                Button("Restore a backup") { importingBackup = true }
                    .frame(minHeight: Metrics.minTapTarget)
            } else {
                Button("Back") {
                    guard let previous = SetupStep(rawValue: step.rawValue - 1) else { return }
                    move(to: previous)
                }
                .frame(minHeight: Metrics.minTapTarget)
            }
        }
        .padding(Metrics.pageInset)
        .background(.regularMaterial)
    }

    private var welcomeQuestion: some View {
        VStack(alignment: .leading, spacing: Metrics.large) {
            BrandGlyph(kind: .spark, size: Metrics.posterGlyph)
            Text("Confidence is a skill. Train it.")
                .typography(.display)
                .accessibilityAddTraits(.isHeader)
                .accessibilityFocused($questionFocused)
            Text("Small, real-world exercises to help you practice communication at your own pace.")
                .typography(.body)
            Label("Three paths. 60 steps each.", systemImage: "mountain.2")
                .typography(.body)
            Label("No streak punishment. No deadline.", systemImage: "calendar")
                .typography(.body)
            Label("Private progress, saved on this device.", systemImage: "lock.shield")
                .typography(.body)
            Text("Skills practice, not therapy. You can always choose a gentler version or stop.")
                .typography(.caption)
                .foregroundStyle(Palette.inkSecondary)
        }
    }

    @ViewBuilder private var question: some View {
        switch step {
        case .welcome: welcomeQuestion
        case .goal: goalQuestion
        case .situation: situationQuestion
        case .difficulty: difficultyQuestion
        }
    }

    private var goalQuestion: some View {
        VStack(alignment: .leading, spacing: Metrics.medium) {
            Text("What would you like to practice?").typography(.display)
                .accessibilityAddTraits(.isHeader)
                .accessibilityFocused($questionFocused)
            Text("Choose the skill you want to practice. Small real-world steps, at your pace.").typography(.body)
            ForEach(Path.allCases, id: \.self) { item in
                option(item.title, detail: item.summary, selected: path == item) { path = item }
            }
            PathPreview(path: path, curriculum: model.curriculum)
        }
    }

    private var situationQuestion: some View {
        VStack(alignment: .leading, spacing: Metrics.medium) {
            Text("Which situation would you like to prepare for?").typography(.display)
                .accessibilityAddTraits(.isHeader)
                .accessibilityFocused($questionFocused)
            ForEach(PracticeSituation.allCases, id: \.self) { item in
                option(item.title, selected: situation == item) { situation = item }
            }
            option("Prefer not to answer", selected: situation == nil) { situation = nil }
        }
    }

    private var difficultyQuestion: some View {
        VStack(alignment: .leading, spacing: Metrics.medium) {
            Text("How should your first steps feel?").typography(.display)
                .accessibilityAddTraits(.isHeader)
                .accessibilityFocused($questionFocused)
            Text("You can change the version of any step before starting.").typography(.body)
            ForEach(StartingPreference.allCases, id: \.self) { item in
                option(item.title, selected: preference == item) { preference = item }
            }
        }
    }

    private func advance() {
        guard !model.busy else { return }
        switch step {
        case .welcome: move(to: .goal)
        case .goal: move(to: .situation)
        case .situation: move(to: .difficulty)
        case .difficulty:
            Task { await model.finishOnboarding(path: path, situation: situation, preference: preference) }
        }
    }

    private func move(to next: SetupStep) {
        guard next != step else { return }
        withAnimation(reduceMotion ? nil : Motion.smooth) { step = next }
    }

    private func option(_ title: String, detail: String? = nil, selected: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack {
                VStack(alignment: .leading, spacing: Metrics.small) {
                    Text(title).typography(.cardTitle)
                    if let detail { Text(detail).typography(.caption).foregroundStyle(Palette.inkSecondary) }
                }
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
    /// "Midnight · Central European Time" rather than a raw identifier like "Europe/Paris".
    static func dayStart(for timezoneID: String) -> String {
        let zone = TimeZone(identifier: timezoneID)
        let name = zone?.localizedName(for: .generic, locale: .current) ?? timezoneID
        return String(localized: "Midnight · \(name)")
    }

    let model: AppModel
    let profile: Profile
    @State private var tab: MainTab = .climb
    @State private var showingPro = false
    @AppStorage("hapticsEnabled") private var hapticsEnabled = true

    var body: some View {
        TabView(selection: $tab) {
            Tab(value: MainTab.climb) {
                ClimbView(model: model, profile: profile)
            } label: { Label { Text("Climb") } icon: { BrandIcon.tabImage(.climb) } }
            Tab(value: MainTab.practice) {
                PracticeView(model: model, preferred: profile.preferredSituation)
            } label: { Label { Text("Practice") } icon: { BrandIcon.tabImage(.practice) } }
            Tab(value: MainTab.growth) {
                GrowthView(model: model, profile: profile)
            } label: { Label { Text("Growth") } icon: { BrandIcon.tabImage(.growth) } }
            Tab(value: MainTab.you) {
                NavigationStack { YouView(model: model, profile: profile, showingPro: $showingPro) }
            } label: { Label { Text("You") } icon: { BrandIcon.tabImage(.you) } }
        }
        .tint(Palette.action(for: profile.selectedPath))
        .environment(\.hapticsEnabled, hapticsEnabled)
        .sheet(isPresented: $showingPro) { ProView(purchases: model.purchases, path: profile.selectedPath) }
    }
}

/// The You tab: the same title, cards and rows as every other tab
/// (see the "Final screens" mockups), keeping native navigation and toggles.
private struct YouView: View {
    let model: AppModel
    let profile: Profile
    @Binding var showingPro: Bool
    @AppStorage("hapticsEnabled") private var hapticsEnabled = true

    private var path: Path { profile.selectedPath }
    private var courage: Int { Path.allCases.reduce(0) { $0 + profile.progress(for: $1).completedCount } }

    var body: some View {
        Form {
            Section {
                VStack(alignment: .leading, spacing: Metrics.medium) {
                    ScreenTitle("You")
                    HStack(spacing: Metrics.medium) {
                        BrandGlyph(kind: .spark, size: Metrics.practicePip * 0.8)
                        VStack(alignment: .leading, spacing: 2) {
                            Text(courage == 1 ? "1 step of courage" : "\(courage) steps of courage").typography(.cardTitle)
                            Text("Pip grows with every step you take.").typography(.caption).foregroundStyle(Palette.inkSecondary)
                        }
                        Spacer(minLength: 0)
                    }
                    .padding(Metrics.cardPadding)
                    .background(Palette.card, in: RoundedRectangle(cornerRadius: Metrics.cardRadius))
                    .accessibilityElement(children: .combine)
                    if !model.purchases.hasPro {
                        HStack(spacing: Metrics.medium) {
                            VStack(alignment: .leading, spacing: 2) {
                                Text("BoldShift Pro").typography(.caption).textCase(.uppercase).foregroundStyle(Palette.goldText)
                                Text("All 60 steps, every path").typography(.cardTitle)
                                Text("Free plan: the first 7 steps of each path.").typography(.caption).foregroundStyle(Palette.inkSecondary)
                            }
                            Spacer(minLength: 0)
                            Button("See plans") { showingPro = true }
                                .buttonStyle(.borderedProminent)
                                .foregroundStyle(Palette.onAction)
                                .tint(Palette.action(for: path))
                                .frame(minHeight: Metrics.minTapTarget)
                        }
                        .padding(Metrics.cardPadding)
                        .background(Palette.goldTint, in: RoundedRectangle(cornerRadius: Metrics.cardRadius))
                    }
                }
                .listRowInsets(EdgeInsets())
                .listRowBackground(Color.clear)
            }
            Section {
                ForEach(Path.allCases, id: \.self) { item in
                    Button {
                        Task { await model.select(item) }
                    } label: {
                        HStack(spacing: Metrics.medium) {
                            Circle().fill(Palette.fill(for: item)).frame(width: 12, height: 12)
                                .frame(width: Metrics.iconTile, height: Metrics.iconTile)
                                .background(Palette.tint(for: item), in: RoundedRectangle(cornerRadius: Metrics.iconTileRadius))
                            Text(item.title).typography(.body).foregroundStyle(Palette.ink)
                            if item == path {
                                Text("Current").typography(.caption)
                                    .foregroundStyle(Palette.action(for: item))
                                    .padding(.horizontal, 7).padding(.vertical, 2)
                                    .background(Palette.tint(for: item), in: Capsule())
                            }
                            Spacer(minLength: 0)
                            Text("\(profile.progress(for: item).completedCount)/60").typography(.caption).foregroundStyle(Palette.inkSecondary)
                        }
                        .frame(minHeight: Metrics.minTapTarget)
                    }
                    .accessibilityValue(item == path ? "Current path" : "")
                    .disabled(model.busy)
                }
            } header: { Eyebrow("Paths") }
            Section {
                NavigationLink { ReminderSettingsView(manager: model.reminders, model: model) } label: {
                    RowLabel(kind: .bell, path: path, title: "Daily reminder")
                }
                Toggle(isOn: $hapticsEnabled) {
                    RowLabel(kind: .haptic, path: path, title: "Haptics")
                }
                LabeledContent {
                    Text(MainView.dayStart(for: profile.timezoneID)).typography(.caption).foregroundStyle(Palette.inkSecondary)
                } label: {
                    RowLabel(kind: .clock, path: path, title: "New day starts")
                }
            } header: { Eyebrow("Preferences") }
            PrivacySettings()
            Section {
                NavigationLink { BackupView(model: model) } label: {
                    RowLabel(kind: .backup, path: path, title: "Backup and restore")
                }
                NavigationLink { RecoveryCopiesView(model: model) } label: {
                    RowLabel(kind: .lock, path: path, title: "Recovery copies")
                }
                EraseDataControl(model: model)
            } header: { Eyebrow("Your data") }
            Section {
                Text("BoldShift is communication skills practice, not therapy.").typography(.caption).foregroundStyle(Palette.inkSecondary)
            }
        }
        .scrollContentBackground(.hidden)
        .background(Palette.ground.ignoresSafeArea())
        .foregroundStyle(Palette.ink)
        .toolbar(.hidden, for: .navigationBar)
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
                Text("Automatic device backups are excluded for BoldShift progress. Export a copy to move to another phone or recover after deleting the app. Exported files contain private data and are not encrypted by BoldShift.")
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
                let data = try ProgressStore.readBackup(at: url)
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
                EraseDataControl(model: model)
            }
            .padding(Metrics.pageInset)
        }
        .disabled(model.busy)
        .fileImporter(isPresented: $importing, allowedContentTypes: [.json]) { result in
            guard case .success(let url) = result, let curriculum = model.curriculum else { return }
            let scoped = url.startAccessingSecurityScopedResource()
            defer { if scoped { url.stopAccessingSecurityScopedResource() } }
            do {
                let data = try ProgressStore.readBackup(at: url)
                let profile = try ProgressStore.validateBackup(data, curriculum: curriculum)
                completed = Path.allCases.reduce(0) { $0 + profile.progress(for: $1).completedCount }
                candidate = data
                confirm = true
            } catch {
                model.message = String(localized: "This is not a valid supported BoldShift backup.")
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
                        model.message = String(localized: "Could not delete the recovery copy.")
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

private struct EraseDataControl: View {
    let model: AppModel
    @Environment(PrivacyLock.self) private var privacy
    @State private var confirming = false

    var body: some View {
        Button("Erase local data", role: .destructive) { confirming = true }
            .frame(minHeight: Metrics.minTapTarget)
            .disabled(model.busy || model.reminders.busy || privacy.authenticating || model.purchases.operation != .idle)
            .alert("Erase all BoldShift data on this device?", isPresented: $confirming) {
                Button("Cancel", role: .cancel) {}
                Button("Erase data", role: .destructive) {
                    Task { await model.eraseLocalData(privacy: privacy) }
                }
            } message: {
                Text("This permanently removes saved progress, reflections, personal exercises, skill check-ins and recovery copies. Reminders and app lock will be turned off. Exported files and Apple purchases are not deleted, and subscriptions are not cancelled. Export a backup first if you want to keep your progress.")
            }
    }
}
