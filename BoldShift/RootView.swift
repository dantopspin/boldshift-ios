import SwiftUI
import UniformTypeIdentifiers

extension Path {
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
extension Variant {
    var title: String {
        switch self {
        case .standard: String(localized: "Standard")
        case .gentle: String(localized: "Gentle")
        case .alternative: String(localized: "Practise privately")
        }
    }
}

struct RootView: View {
    @Bindable var model: AppModel
    @State private var toasts = ToastCenter()
    @AppStorage("soundsEnabled") private var soundsEnabled = true
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    /// Pip's stretch has been seen. Once per start of the app: coming back to it never waits.
    @State private var launchSeen = false
    private var showsLaunch: Bool { if case .loading = model.launch { true } else { !launchSeen } }
    var body: some View {
        ZStack {
            if showsLaunch {
                // It fades away over the app, which is already whole behind it and takes the first tap.
                LaunchScene().zIndex(1).transition(.opacity).allowsHitTesting(false)
            } else {
                Group {
                    switch model.launch {
                    case .loading: EmptyView()
                    case .onboarding: OnboardingView(model: model)
                    case .ready(let profile): MainView(model: model, profile: profile)
                    case .failed: RecoveryView(model: model)
                    }
                }
                .transition(.identity) // design-lint: ignore -- nothing moves
            }
        }
        .animation(Motion.change(reduceMotion), value: showsLaunch)
        .task {
            // Loading goes on meanwhile, so this is the whole wait and not added to it.
            do { try await Task.sleep(for: .seconds(reduceMotion ? Motion.stillLaunchHold : Motion.launchHold)) } catch { return }
            launchSeen = true
        }
        .toastHost(toasts)
        .environment(\.soundsEnabled, soundsEnabled)
        .task(id: soundsEnabled) {
            if soundsEnabled { await SoundPlayer.shared.prepare() }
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
                .padding(Inset.row)
                .frame(maxWidth: .infinity, minHeight: Metrics.primaryHeight)
                .foregroundStyle(enabled ? Palette.onAction : Palette.inkSecondary)
                .background(enabled ? Palette.action(for: path) : Palette.control,
                            in: RoundedRectangle(cornerRadius: Metrics.buttonRadius))
                .background(alignment: .bottom) {
                    // The 4 pt lip under every primary button (mockups: "buttons look like buttons").
                    RoundedRectangle(cornerRadius: Metrics.buttonRadius)
                        .fill(enabled ? Palette.actionDeep(for: path) : Palette.hairline)
                        .offset(y: Metrics.buttonLip)
                }
                .padding(.bottom, Metrics.buttonLip)
        }
        .buttonStyle(PressableButtonStyle())
    }
}

private enum MainTab: String, Hashable { case climb, practice, growth, you }
struct MainView: View {
    /// "Midnight · Central European Time" rather than a raw identifier like "Europe/Paris".
    static func dayStart(for timezoneID: String) -> String {
        let zone = TimeZone(identifier: timezoneID)
        let name = zone?.localizedName(for: .generic, locale: .current) ?? timezoneID
        return String(localized: "Midnight · \(name)")
    }

    let model: AppModel
    let profile: Profile
    @State private var tab: MainTab
    @AppStorage(ClimbRoute.key) private var climbRequest = ""
    init(model: AppModel, profile: Profile) {
        self.model = model
        self.profile = profile
        _tab = State(initialValue: Self.initialTab(kept: model.place.tab))
    }
    /// The tab they left within the hour, or Climb. Debug only: `-tab practice` opens on that tab.
    private static func initialTab(kept: String?) -> MainTab {
        #if DEBUG
        let arguments = ProcessInfo.processInfo.arguments
        if let index = arguments.firstIndex(of: "-tab"), arguments.indices.contains(index + 1),
           let tab = MainTab(rawValue: arguments[index + 1]) { return tab }
        #endif
        return kept.flatMap(MainTab.init) ?? .climb
    }
    @State private var showingPro = false
    @State private var plansReason = PlansReason.browse
    /// Going to another path's trail, from You.
    @State private var travel = TrailTravel()
    @AppStorage("hapticsEnabled") private var hapticsEnabled = true
    @AppStorage("soundsEnabled") private var soundsEnabled = true

    var body: some View {
        TabView(selection: $tab) {
            Tab(value: MainTab.climb) {
                ClimbView(model: model, profile: profile, isActive: tab == .climb && !showingPro && model.routeHolds.isEmpty) { tab = .practice }
                    .overlay { if let trip = travel.trip { TrailTravelView(travel: travel, trip: trip).id(trip.id) } }
            } label: { Label { Text("Climb") } icon: { BrandIcon.tabImage(.climb) } }
            Tab(value: MainTab.practice) {
                PracticeView(model: model, preferred: profile.preferredSituation) { destination in
                    Task {
                        if destination != profile.selectedPath { guard await model.select(destination) else { return } }
                        tab = .climb
                    }
                }
            } label: { Label { Text("Practice") } icon: { BrandIcon.tabImage(.practice) } }
            Tab(value: MainTab.growth) {
                GrowthView(model: model, profile: profile)
            } label: { Label { Text("Growth") } icon: { BrandIcon.tabImage(.growth) } }
            Tab(value: MainTab.you) {
                NavigationStack { YouView(model: model, profile: profile, showingPro: $showingPro, plansReason: $plansReason, travel: travel) { tab = .climb } }
            } label: { Label { Text("You") } icon: { BrandIcon.tabImage(.you) } }
        }
        .environment(travel)
        .onChange(of: tab, initial: true) { _, tab in
            model.place.tab = tab.rawValue
            guard tab != .climb else { return }
            // Leaving mid-move ends it; Pip is on the new trail when they come back.
            if let trip = travel.trip { travel.land(trip.id) }
            travel.stopGreeting()
        }
        .haptic(.commit, trigger: travel.landings)
        .onChange(of: climbRequest) { _, _ in model.request(.climb) }
        .tint(Palette.accent(for: profile.selectedPath))
        .environment(\.hapticsEnabled, hapticsEnabled)
        .environment(\.soundsEnabled, soundsEnabled)
        .onChange(of: model.climbRequest?.id, initial: true) { _, _ in routePending() }
        .onChange(of: model.routeHolds.isEmpty) { _, _ in routePending() }
        .onChange(of: model.busy) { _, _ in routePending() }
        .plansSheet(isPresented: $showingPro, model: model, profile: profile, reason: plansReason, holdsRoute: true) {
            plansReason = .browse
            routePending()
        }
        .environment(model)
    }

    private func routePending() {
        guard let request = model.climbRequest else { return }
        guard !request.expired else { model.clearRequest(); return }
        guard !showingPro, !model.busy, model.routeHolds.isEmpty else { return }
        tab = .climb
    }
}

/// A presented surface may have unsaved text or an active interaction. The
/// root waits until it disappears; an incoming link never dismisses it.
private struct ClimbRouteHold: ViewModifier {
    let model: AppModel?
    @State private var id = UUID()
    func body(content: Content) -> some View {
        content
            .onAppear { model?.holdRoute(id) }
            .onDisappear { model?.releaseRoute(id) }
    }
}

extension View {
    func holdClimbRoute(_ model: AppModel?) -> some View {
        modifier(ClimbRouteHold(model: model))
    }
}

/// The You tab: the same title, cards and rows as every other tab
/// (see the "Final screens" mockups), keeping native navigation and toggles.
private struct YouView: View {
    let model: AppModel
    let profile: Profile
    @Binding var showingPro: Bool
    @Binding var plansReason: PlansReason
    let travel: TrailTravel
    let onTravel: () -> Void
    private enum Sheet: Identifiable {
        case switching(Path), profile, support, event
        var id: String {
            switch self {
            case .switching(let path): "switching-\(path.rawValue)"
            case .profile: "profile"
            case .support: "support"
            case .event: "event"
            }
        }
    }
    @State private var sheet: Sheet?
    /// The path they said yes to, until the sheet has closed.
    @State private var agreed: Path?
    /// "See plans" on a locked path: the plans open once the tray has closed.
    @State private var wants: Path?
    private func access(_ item: Path) -> PathAccess { profile.access(to: item, entitled: model.purchases.hasPro) }
    @State private var eventCover: EventCover?
    @State private var eventSheetHeight: CGFloat = 0
    @State private var picture = PagePicture.Source()
    /// The picture on the profile card, in window space: where Pip hops from to a new trail.
    @State private var pipFrame: CGRect = .zero
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @AppStorage("hapticsEnabled") private var hapticsEnabled = true
    @AppStorage("soundsEnabled") private var soundsEnabled = true
    @AppStorage("backup.lastExport") private var lastExport: Double = 0
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    @Environment(PrivacyLock.self) private var privacy
    private var path: Path { profile.selectedPath }
    /// Getting ready a little every day, beside the climb.
    private var again: RepeatPlan? { model.day(for: profile).flatMap { profile.openRepeat(today: $0) } }
    private var eventPhase: EventPhase? { model.day(for: profile).flatMap { profile.eventPhase(today: $0) } }

    /// Dot, title, count and a tick on the current one in one row; at accessibility sizes the
    /// title takes its own line and the rest sits under it, so nothing breaks mid-word.
    @ViewBuilder private func pathRow(_ item: Path) -> some View {
        let dot = Circle().fill(Palette.fill(for: item)).frame(width: 12, height: 12)
            .frame(width: Metrics.iconTile, height: Metrics.iconTile)
            .background(Palette.tint(for: item), in: RoundedRectangle(cornerRadius: Metrics.iconTileRadius))
        let title = Text(item.title).typography(.label).foregroundStyle(Palette.ink)
        let current = Text("Current").typography(.caption)
            .foregroundStyle(Palette.accent(for: item))
            .padding(.horizontal, Space.close).padding(.vertical, Space.tight)
            .background(Palette.tint(for: item), in: Capsule())
        let count = Text("\(profile.progress(for: item).completedCount)/60").typography(.label).foregroundStyle(Palette.inkSecondary)
        let locked = model.purchases.checked && access(item) == .locked
        if dynamicTypeSize.isAccessibilitySize {
            VStack(alignment: .leading, spacing: Space.tight) {
                title.fixedSize(horizontal: false, vertical: true)
                HStack(spacing: Space.close) {
                    if item == path { current }
                    if locked { Text("With Pro").typography(.caption).foregroundStyle(Palette.goldText) }
                    count
                }
            }
            .frame(maxWidth: .infinity, minHeight: Metrics.minTapTarget, alignment: .leading)
        } else {
            HStack(spacing: Space.beside) {
                dot
                title
                Spacer(minLength: 0)
                count
                // Tapping chooses the path right here, so it shows a choice, not an arrow to another page.
                Image(systemName: item == path ? "checkmark.circle.fill" : locked ? "lock.fill" : "circle").font(locked ? .body : .title3)
                    .foregroundStyle(item == path ? Palette.accent(for: item) : locked ? Palette.goldText : Palette.disabledMark)
                    .frame(width: 24)
                    .accessibilityHidden(true)
            }
            .frame(minHeight: Metrics.minTapTarget)
        }
    }
    /// Lights the row, switches, then goes to the new trail: Pip leaves this page and lands there.
    private func go(to item: Path) {
        guard travel.choose(item) else { return }
        Task {
            guard await model.select(item) else { travel.cancel(); return }
            // Long enough to see the choice land before the page moves.
            do { try await Task.sleep(for: .seconds(0.12)) } catch { travel.cancel(); return }
            // At accessibility sizes the Climb has no trail to land on, so the page only fades.
            let fades = reduceMotion || dynamicTypeSize.isAccessibilitySize
            // Their own photo stays on the page; Pip's face leaves it.
            let staysPut = fades || profile.person.photoID != nil
            travel.leave(for: item, page: picture.take(removing: staysPut ? .null : pipFrame), start: pipFrame, fades: fades)
            onTravel()
            AccessibilityNotification.Announcement(String(localized: "You're on \(item.title). Your other paths are kept.")).post()
        }
    }

    var body: some View {
        Form {
            Group {
                Section {
                    VStack(alignment: .leading, spacing: Space.peer) {
                        // The list row clips at its edge; the heavy "Y" leans past it.
                        ScreenTitle("You").padding(.leading, Space.tight)
                        ProfileCard(model: model, profile: profile, onAvatar: { pipFrame = $0 }) { sheet = .profile }
                        if let again {
                            EventRow(profile: profile, phase: nil, again: again, today: model.day(for: profile) ?? 0) { eventCover = .steps(again) }
                                .disabled(model.busy)
                        }
                        // Always its own row: a real event can come up in the meantime.
                        EventRow(profile: profile, phase: eventPhase, again: nil, today: model.day(for: profile) ?? 0) {
                            if eventPhase == nil { eventCover = .add } else { sheet = .event }
                        }
                        .disabled(model.busy)
                        if !model.purchases.checked {
                            ProgressView("Checking access").frame(maxWidth: .infinity)
                        } else if !model.purchases.hasPro {
                            // Button beside the text, or below it at accessibility sizes.
                            let proLayout = dynamicTypeSize.isAccessibilitySize
                                ? AnyLayout(VStackLayout(alignment: .leading, spacing: Space.beside))
                                : AnyLayout(HStackLayout(spacing: Space.beside))
                            proLayout {
                                VStack(alignment: .leading, spacing: Space.tight) {
                                    Text("BoldShift Pro").typography(.cardTitle)
                                    Text("All 60 steps, every path").typography(.caption).foregroundStyle(Palette.inkSecondary)
                                }
                                Spacer(minLength: 0)
                                Button("See plans") { plansReason = .browse; showingPro = true }
                                    .buttonStyle(PrimaryFillStyle(path: path))
                                    .fixedSize(horizontal: !dynamicTypeSize.isAccessibilitySize, vertical: false)
                            }
                            .padding(Inset.card)
                            .background(Palette.card, in: RoundedRectangle(cornerRadius: Metrics.cardRadius))
                        }
                    }
                    .listRowInsets(EdgeInsets())
                    .listRowBackground(Color.clear)
                }
                if model.purchases.hasPro {
                    // Pro owners keep a way back to their plan: Manage and Restore live on that sheet.
                    Section {
                        Button { plansReason = .browse; showingPro = true } label: {
                            HStack(spacing: Space.beside) {
                                RowLabel(kind: .tent, path: path, title: "BoldShift Pro")
                                Spacer(minLength: 0)
                                Text("Active").typography(.caption).foregroundStyle(Palette.goldText)
                                Image(systemName: "chevron.right").font(.footnote.weight(.bold)).foregroundStyle(Palette.disabledMark)
                                    .accessibilityHidden(true)
                            }
                        }
                        .foregroundStyle(Palette.ink)
                        .accessibilityIdentifier("you.pro.active")
                    }
                }
                Section {
                    ForEach(Path.allCases, id: \.self) { item in
                        Button {
                            guard item != path else { return }
                            sheet = .switching(item)
                        } label: {
                            pathRow(item)
                                .background {
                                    if travel.isLit(item) {
                                        RoundedRectangle(cornerRadius: Metrics.optionRadius).fill(Palette.tint(for: item))
                                            .strokeBorder(Palette.fill(for: item), lineWidth: Stroke.selected)
                                            .padding(.horizontal, -Space.beside)
                                            .transition(.opacity)
                                    }
                                }
                        }
                        .accessibilityHint(item == path ? "" : access(item) == .locked ? "Shows what's free and what comes with Pro." : "Asks before switching to this path.")
                        .accessibilityValue(item == path ? "Current path" : access(item) == .locked ? "With Pro" : "")
                        // Until the App Store has answered, a path that may be theirs isn't called locked.
                        .disabled(model.busy || (!model.purchases.checked && access(item) != .open))
                    }
                } header: { Eyebrow(model.purchases.checked && !model.purchases.hasPro ? "Paths · two are free" : "Paths · tap to switch") }
                Section {
                    NavigationLink { ReminderSettingsView(manager: model.reminders, model: model) } label: {
                        RowLabel(kind: .bell, path: path, title: "Daily reminder")
                    }
                    // Older setups may have saved "10 minutes", which always gave the same steps as 5.
                    Picker(selection: Binding(get: { profile.preference == .gentle ? .gentle : .standard },
                                              set: { value in Task { await model.setPreference(value) } })) {
                        Text("2 minutes").tag(StartingPreference.gentle)
                        Text("5 or more").tag(StartingPreference.standard)
                    } label: {
                        RowLabel(kind: .clock, path: path, title: "Daily time")
                    }
                    .disabled(model.busy)
                    .accessibilityHint("2 minutes suggests the gentle version of each step first.")
                    Toggle(isOn: $hapticsEnabled) {
                        RowLabel(kind: .haptic, path: path, title: "Haptics")
                    }
                    .tint(Palette.action(for: path))
                    Toggle(isOn: $soundsEnabled) {
                        RowLabel(kind: .sound, path: path, title: "Sounds")
                    }
                    .tint(Palette.action(for: path))
                    .accessibilityHint("Quiet sounds when you start and finish a step. They follow the silent switch.")
                    if model.widgetProgressAvailable {
                        Toggle(isOn: Binding(get: { model.widgetProgressEnabled && !privacy.enabled },
                                             set: { model.setWidgetProgress($0) })) {
                            RowLabel(kind: .climb, path: path, title: "Sparks on the widget")
                        }
                        .tint(Palette.action(for: path))
                        .disabled(privacy.enabled || model.busy)
                        .accessibilityIdentifier("you.widget.progress")
                        Text(privacy.enabled ? "App lock keeps the widget private."
                             : "Shows how many sparks you have and whether today's step is done. Lock Screen widgets stay private.")
                            .typography(.caption).foregroundStyle(Palette.inkSecondary)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    LabeledContent {
                        Text(MainView.dayStart(for: profile.timezoneID)).typography(.caption).foregroundStyle(Palette.inkSecondary)
                    } label: {
                        RowLabel(kind: .clock, path: path, title: "New day starts")
                    }
                } header: { Eyebrow("Preferences") }
                PrivacySettings(path: path)
                Section {
                    NavigationLink { BackupView(model: model) } label: {
                        LabeledContent {
                            Text(lastExport > 0 ? Date(timeIntervalSince1970: lastExport).formatted(.relative(presentation: .named))
                                                : String(localized: "Not yet"))
                                .typography(.caption)
                                .foregroundStyle(Palette.inkSecondary)
                        } label: {
                            RowLabel(kind: .backup, path: path, title: "Backup and restore")
                        }
                    }
                    NavigationLink { RecoveryCopiesView(model: model) } label: {
                        RowLabel(kind: .lock, path: path, title: "Recovery copies")
                    }
                    EraseDataControl(model: model)
                } header: { Eyebrow("Your data") }
                Section {
                    Button { sheet = .support } label: { RowLabel(kind: .practice, path: path, title: "Need more support?") }
                        .foregroundStyle(Palette.ink)
                    Text("BoldShift is communication skills practice, not therapy.").typography(.caption).foregroundStyle(Palette.inkSecondary)
                }
                AboutSection(path: path)
            }
            .listRowBackground(Palette.card)
        }
        .scrollContentBackground(.hidden)
        .background { PagePicture(source: picture) }
        .animation(Motion.choose(reduceMotion), value: travel.isLit(path))
        // The trip starts once the sheet is gone, so Pip leaves from a page that is in view.
        .sheet(item: $sheet, onDismiss: {
            if let wanted = wants {
                wants = nil
                plansReason = .path(wanted)
                showingPro = true
                return
            }
            guard let path = agreed else { return }
            agreed = nil
            go(to: path)
        }) { shown in
            Group {
                switch shown {
                case .switching(let new):
                    TrayContainer {
                        PathSwitchTray(model: model, profile: profile, path: new, access: access(new),
                                       onSwitch: { agreed = new; sheet = nil }, onStay: { sheet = nil },
                                       onPlans: { wants = new; sheet = nil })
                    }
                case .profile:
                    TrayContainer { ProfileEditor(model: model, person: profile.person, path: path) { sheet = nil } }
                case .support:
                    TrayContainer { SupportTray { sheet = nil } }
                case .event:
                    eventSheet
                }
            }
            .holdClimbRoute(model)
        }
        .eventCover($eventCover, model: model) { destination in
            if path == destination { onTravel() } else { go(to: destination) }
        }
        .listSectionSpacing(Space.peer)
        .contentMargins(.top, Space.close, for: .scrollContent)
        .contentMargins(.horizontal, Inset.page, for: .scrollContent)
        .environment(\.defaultMinListRowHeight, Metrics.rowHeight - 8)
        .clippedBelowStatusBar()
        .background(Palette.ground.ignoresSafeArea())
        .foregroundStyle(Palette.ink)
        .toolbar(.hidden, for: .navigationBar)
    }

    /// The countdown of the event on the climb.
    @ViewBuilder private var eventSheet: some View {
        if let today = model.day(for: profile), let event = profile.event {
            EventSheet(model: model, profile: profile, today: today,
                       page: event.eventDay.map { $0 < today } ?? false ? .after : .days, onHeight: { eventSheetHeight = $0 })
                .contentMargins(.all, 0, for: .scrollContent)
                .presentationDetents(dynamicTypeSize.isAccessibilitySize || eventSheetHeight <= 0
                                     ? [.large] : [.height(eventSheetHeight)])
        }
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
    @Environment(ToastCenter.self) private var toasts
    /// When a backup was last exported (seconds since 1970; 0 = never). iPhone
    /// backups carry progress to a new phone; this is an extra copy, so "Not yet" is no warning.
    @AppStorage("backup.lastExport") private var lastExport: Double = 0
    private var backupPath: Path {
        if case .ready(let profile) = model.launch { return profile.selectedPath }
        return .social
    }
    private enum Flow { case idle, preparing, exporting, importing, confirming, restoring }
    @State private var flow: Flow = .idle
    @State private var document: BackupDocument?
    @State private var pendingData: Data?
    @State private var pendingCount = 0
    @State private var status: String?
    @State private var inspectionTask: Task<Void, Never>?
    private func binding(_ value: Flow) -> Binding<Bool> {
        Binding(get: { flow == value }, set: { shown in
            if !shown && flow == value { flow = .idle }
        })
    }

    var body: some View {
        Form {
            Group {
                Section("Export") {
                    Text("Your progress is part of your iPhone backups, so it moves with you to a new phone. A backup file is an extra copy, for when you don't use iPhone backups or want to delete the app. It holds your progress, reflections and photos, and your name and picture if you added them. It's private and isn't encrypted by BoldShift.")
                        .typography(.body)
                    LabeledContent("Last backup") {
                        Text(lastExport > 0 ? Date(timeIntervalSince1970: lastExport).formatted(date: .abbreviated, time: .omitted)
                                            : String(localized: "Not yet"))
                            .foregroundStyle(Palette.inkSecondary)
                    }
                    .typography(.label)
                    Button("Export backup") {
                        flow = .preparing
                        Task {
                            do {
                                document = BackupDocument(data: try await model.exportBackup())
                                flow = .exporting
                            } catch {
                                flow = .idle
                                status = "Could not prepare a complete backup. A memory photo may be missing, unreadable or too large."
                            }
                        }
                    }
                    .buttonStyle(PrimaryFillStyle(path: backupPath))
                    .listRowSeparator(.hidden)
                }
                Section("Restore") {
                    Text("Restoring replaces current progress and memory photos. Your current data is kept in Recovery copies. If a full archive cannot be made, its progress and local photo references are retained on this device. Older backups may not contain photos.")
                        .typography(.body)
                    Button("Choose backup file") { flow = .importing }
                        .buttonStyle(SecondaryFillStyle())
                        .listRowSeparator(.hidden)
                }
                if let status { Text(status).typography(.caption) }
            }
            .listRowBackground(Palette.card)
        }
        .disabled(flow != .idle || model.busy)
        .navigationTitle("Backup and restore")
        .brandPage()
        .fileExporter(isPresented: binding(.exporting), document: document, contentType: .json, defaultFilename: "BoldShift-backup") { result in
            document = nil
            flow = .idle
            switch result {
            case .success:
                status = nil
                lastExport = Date.now.timeIntervalSince1970
                toasts.show(String(localized: "Backup saved"))
            case .failure: status = "Backup export did not complete."
            }
        }
        .fileImporter(isPresented: binding(.importing), allowedContentTypes: [.json]) { result in
            flow = .idle
            guard case .success(let url) = result, let curriculum = model.curriculum else { return }
            flow = .preparing
            inspectionTask = Task {
                do {
                    let inspected = try await ProgressStore.inspectBackup(at: url, curriculum: curriculum)
                    guard !Task.isCancelled else { return }
                    pendingCount = inspected.completed
                    pendingData = inspected.data
                    flow = .confirming
                    inspectionTask = nil
                } catch {
                    guard !Task.isCancelled else { return }
                    inspectionTask = nil
                    flow = .idle
                    status = "This file is not a valid supported BoldShift backup."
                }
            }
        }
        .onDisappear {
            if inspectionTask != nil {
                inspectionTask?.cancel()
                inspectionTask = nil
                if flow == .preparing { flow = .idle }
            }
        }
        .alert("Replace current progress?", isPresented: binding(.confirming)) {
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
            Text("This backup contains \(completedSteps(pendingCount)). It replaces current progress and photos. Your previous progress is retained; if a photo is unavailable, its local reference is kept.")
        }
    }
}

private struct RecoveryView: View {
    let model: AppModel
    @State private var importing = false
    @State private var inspecting = false
    @State private var inspectionTask: Task<Void, Never>?
    @State private var candidate: Data?
    @State private var confirm = false
    @State private var completed = 0
    var body: some View {
        // The most worrying moment in the app: lead with "safe", one clear next step,
        // the backup as the second, and erase as a quiet link behind a hold.
        ScrollView {
            VStack(alignment: .leading, spacing: Space.peer) {
                PipView(size: PipSize.medium, mood: .listening)
                    .accessibilityHidden(true)
                VStack(alignment: .leading, spacing: Space.close) {
                    Text("Your progress is safe").typography(.caption).textCase(.uppercase).tracking(0.5)
                        .foregroundStyle(Palette.goldText)
                    Text("BoldShift couldn't open your climb").typography(.display)
                        .fixedSize(horizontal: false, vertical: true)
                        .accessibilityAddTraits(.isHeader)
                    Text("Nothing has been reset or deleted. If your iPhone was locked when BoldShift opened, unlock it and try again.")
                        .typography(.body).foregroundStyle(Palette.inkSecondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
                Button("Try again") { Task { await model.load() } }
                    .buttonStyle(PrimaryFillStyle(path: .social))
                if model.curriculum != nil {
                    VStack(alignment: .leading, spacing: Space.beside) {
                        Text("Have a backup?").typography(.cardTitle)
                        Text("Choose a BoldShift backup file to restore from it. The unreadable original is kept privately, so nothing is lost.")
                            .typography(.caption).foregroundStyle(Palette.inkSecondary)
                            .fixedSize(horizontal: false, vertical: true)
                        Button("Choose a backup") { importing = true }
                            .buttonStyle(SecondaryFillStyle())
                            .padding(.top, Space.tight)
                    }
                    .padding(Inset.card)
                    .background(Palette.card, in: RoundedRectangle(cornerRadius: Metrics.cardRadius))
                }
                EraseDataControl(model: model)
                    .frame(maxWidth: .infinity)
            }
            .padding(Inset.page)
            .padding(.top, Space.section)
        }
        .background(Palette.ground.ignoresSafeArea())
        .foregroundStyle(Palette.ink)
        .disabled(model.busy || inspecting)
        .fileImporter(isPresented: $importing, allowedContentTypes: [.json]) { result in
            guard case .success(let url) = result, let curriculum = model.curriculum else { return }
            inspecting = true
            inspectionTask = Task {
                do {
                    let inspected = try await ProgressStore.inspectBackup(at: url, curriculum: curriculum)
                    guard !Task.isCancelled else { return }
                    completed = inspected.completed
                    candidate = inspected.data
                    confirm = true
                } catch {
                    guard !Task.isCancelled else { return }
                    model.message = String(localized: "This is not a valid supported BoldShift backup.")
                }
                inspecting = false
                inspectionTask = nil
            }
        }
        .onDisappear {
            inspectionTask?.cancel()
            inspectionTask = nil
            inspecting = false
        }
        .alert("Recover from this backup?", isPresented: $confirm) {
            Button("Recover progress") {
                guard let data = candidate else { return }
                candidate = nil
                Task { _ = await model.recover(data) }
            }
            Button("Cancel", role: .cancel) { candidate = nil }
        } message: {
            Text("This backup has \(completedSteps(completed)). The original unreadable file will be retained privately.")
        }
    }
}

private struct RecoveryCopiesView: View {
    let model: AppModel
    @State private var files: [RetainedRecoveryFile] = []
    @State private var pending: RetainedRecoveryFile?
    @State private var confirming = false
    @State private var toRestore: RetainedRecoveryFile?
    @Environment(ToastCenter.self) private var toasts
    @State private var loading = true
    @State private var failed = false

    var body: some View {
        List {
            Group {
                Section {
                    Text("Recovery copies keep earlier progress. Local-only copies depend on photo files still on this iPhone, so some photos may be unavailable. Copies may contain private information.")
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
                                VStack(alignment: .leading, spacing: Space.tight) {
                                    Text(file.requiresLocalPhotos ? "Local progress copy" : "Recovery copy")
                                    if file.requiresLocalPhotos {
                                        Text("Some photos may be unavailable").typography(.caption)
                                            .foregroundStyle(Palette.inkSecondary)
                                    }
                                    if let date = file.modifiedAt {
                                        Text(date.formatted(date: .abbreviated, time: .shortened))
                                            .typography(.caption)
                                    }
                                    Text(ByteCountFormatter.string(fromByteCount: Int64(file.byteCount), countStyle: .file))
                                        .typography(.caption)
                                }
                                Spacer()
                                Button("Restore") { toRestore = file }
                                    .buttonStyle(.bordered)
                                    .disabled(model.busy)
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
            .listRowBackground(Palette.card)
        }
        .navigationTitle("Recovery copies")
        .brandPage()
        .task { await refresh() }
        .alert("Restore this copy?", isPresented: Binding(get: { toRestore != nil }, set: { if !$0 { toRestore = nil } }), presenting: toRestore) { file in
            Button("Restore copy") {
                toRestore = nil
                Task {
                    if await model.restoreRetainedCopy(id: file.id) {
                        toasts.show(String(localized: "Copy restored"))
                        await refresh()
                    }
                }
            }
            Button("Cancel", role: .cancel) { toRestore = nil }
        } message: { file in
            Text(file.requiresLocalPhotos
                 ? "This copy depends on local photo files; any unavailable photos remain unavailable. Your current progress is kept as a new copy."
                 : "It replaces your current progress, which is kept as a new copy.")
        }
        .alert("Permanently delete this recovery copy?", isPresented: $confirming) {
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
            .typography(.label)
            .foregroundStyle(Palette.destructiveText)
            .frame(minHeight: Metrics.minTapTarget)
            .disabled(model.busy || model.reminders.busy || privacy.authenticating || model.purchases.operation != .idle)
            // CDialog: destructive actions confirm with a hold, in a tray.
            .traySheet(isPresented: $confirming) {
                VStack(alignment: .leading, spacing: Space.beside) {
                    Text("Erase all BoldShift data on this device?").typography(.title)
                    Text("This permanently removes saved progress, reflections, photos, brave moments, your own challenges, skill check-ins and recovery copies. Reminders and app lock will be turned off. Exported files, older iPhone backups and Apple purchases are not deleted, and subscriptions are not cancelled. Export a backup first if you want to keep your progress.")
                        .typography(.caption).foregroundStyle(Palette.inkSecondary)
                        .fixedSize(horizontal: false, vertical: true)
                    HoldToConfirmButton(title: "Hold to erase") {
                        confirming = false
                        Task { await model.eraseLocalData(privacy: privacy) }
                    }
                    Button("Keep my data") { confirming = false }
                        .buttonStyle(SecondaryFillStyle())
                }
            }
    }
}
