import SwiftUI
import Observation
import WidgetKit

@main
struct BoldShiftApp: App {
    @State private var model: AppModel
    @Environment(\.scenePhase) private var scenePhase
    /// Notification taps arrive before the first screen, so this is ready from the start.
    private let responder: ReminderResponder
    init() {
        BrandAppearance.apply()
        let model = AppModel()
        _model = State(initialValue: model)
        responder = ReminderResponder { [weak model] in model?.request(.step) }
    }
    var body: some Scene {
        WindowGroup {
            PrivacyGate(model: model)
                #if DEBUG
                // The picture tests ask for night here: a slow simulator can miss the system's own switch.
                .preferredColorScheme(ProcessInfo.processInfo.arguments.contains("-night") ? .dark : nil)
                #endif
                .task { await model.purchases.monitor() }
                .onOpenURL { url in
                    guard url.scheme == "boldshift" else {
                        if url.host == ShareLinks.site?.host, let invite = StepInvite(url: url) { model.request(.friend(invite)) }
                        return
                    }
                    switch url.host {
                    case "climb": model.request(.climb)
                    case "with": if let invite = StepInvite(url: url) { model.request(.friend(invite)) }
                    case "step": model.request(.step)
                    case "finish":
                        let key = URLComponents(url: url, resolvingAgainstBaseURL: false)?
                            .queryItems?.first(where: { $0.name == "attempt" })?.value
                        model.request(.finish, activityKey: key)
                    default: break
                    }
                }
                .onChange(of: scenePhase) { _, phase in if phase == .background { model.place.leave() } }
                .task(id: scenePhase) {
                    guard scenePhase == .active else { return }
                    // Reconcile the disposable snapshot on foreground as well as on a durable write.
                    model.refreshWidgetProgress()
                    // At launch `monitor` checks purchases and the token below handles the rest.
                    if case .loading = model.launch { return }
                    await model.purchases.refresh()
                    await model.reconcileStepActivity()
                    await model.renewReminders()
                }
                .task(id: model.activityReconciliationToken) { await model.reconcileStepActivity() }
                .task(id: model.reminderState) { await model.renewReminders() }
        }
    }
}

struct RehearsalHandoff: Equatable {
    let target: RehearsalStepTarget
    let line: String?
}

struct ClimbRequest: Equatable {
    /// The step page, finishing the step that's under way, or a step a friend asked them along for.
    enum Kind: Equatable { case climb, step, finish, friend(StepInvite) }
    let kind: Kind
    var activityKey: String? = nil
    var rehearsal: RehearsalHandoff? = nil
    var id = UUID()
    var madeAt = Date.now
    var expired: Bool { Date.now.timeIntervalSince(madeAt) > 120 }
}

@MainActor @Observable
final class AppModel {
    enum Launch {
        case loading, onboarding, ready(Profile), failed
    }
    let purchases = PurchaseManager()
    let reminders = ReminderManager()
    let stepActivity = StepActivityManager()
    /// Where they were and what they hadn't finished, for when iOS closes the app.
    let place = PlaceKeeper()
    private(set) var launch: Launch = .loading
    private(set) var curriculum: Curriculum?
    private(set) var busy = false
    var message: String?
    /// Somewhere on Climb that a link, a reminder or the plans page asked to open. Kept until
    /// Climb can show it, and dropped after two minutes so it never opens out of the blue.
    private(set) var climbRequest: ClimbRequest?
    func request(_ kind: ClimbRequest.Kind, activityKey: String? = nil) {
        climbRequest = ClimbRequest(kind: kind, activityKey: activityKey)
    }
    func requestRehearsedStep(_ target: RehearsalStepTarget, line: String?) {
        climbRequest = ClimbRequest(kind: .step, rehearsal: RehearsalHandoff(target: target, line: line))
    }

    // Presented editors/rehearsals on other tabs retain their own state until dismissed.
    // A set (rather than a Boolean) handles nested presentations independently.
    private(set) var routeHolds: Set<UUID> = []
    func holdRoute(_ id: UUID) { routeHolds.insert(id) }
    func releaseRoute(_ id: UUID) { routeHolds.remove(id) }
    func clearRequest() { climbRequest = nil }
    @ObservationIgnored private var store: ProgressStore?
    @ObservationIgnored private var savedSetup: Profile?
    @ObservationIgnored private var offersReminderOnClimb = false
    #if DEBUG
    // Seeded UI tests can exercise a rejected completion without modifying real progress.
    @ObservationIgnored private var repeatSaveFailureInjected = false
    #endif

    /// This is a device display preference, not a rehearsal history or part of
    /// the progress archive. Debug seeds never read or change real preferences.
    private(set) var revisitPreferences = RevisitPreferences()

    private func revisitURL() throws -> URL {
        try storageURL().deletingLastPathComponent().appendingPathComponent("revisit-preferences.json")
    }

    private func loadRevisitPreferences() {
        guard !isSeeded, let url = try? revisitURL(),
              let size = try? url.resourceValues(forKeys: [.fileSizeKey]).fileSize, size <= 32_768 else {
            revisitPreferences = .init()
            return
        }
        revisitPreferences = RevisitPreferences.read(try? Data(contentsOf: url))
    }

    private func saveRevisitPreferences(_ value: RevisitPreferences) {
        if isSeeded { revisitPreferences = value; return }
        do {
            let bytes = try JSONEncoder().encode(value)
            guard bytes.count <= 32_768 else { throw JourneyError.invalidState }
            // Protected like the rest of ProgressStore's folder, and in iPhone backups with it.
            try bytes.write(to: revisitURL(), options: [.atomic, .completeFileProtection])
            revisitPreferences = value
        } catch {
            message = String(localized: "Your suggestion preference could not be saved. Please try again.")
        }
    }

    func chooseRevisit(_ decision: RevisitPreferences.Decision, step: RevisitSuggestion) {
        guard !busy, case .ready(let profile) = launch, profile.selectedPath == step.path,
              let today = day(for: profile) else { return }
        var changed = revisitPreferences
        if changed.choose(decision, step: step, progress: profile.progress(for: step.path), today: today) {
            saveRevisitPreferences(changed)
        }
    }

    func practisedRevisit(_ step: RevisitSuggestion) {
        guard !busy, case .ready(let profile) = launch, profile.selectedPath == step.path,
              let today = day(for: profile) else { return }
        var changed = revisitPreferences
        if changed.pauseAfterPractice(step: step, progress: profile.progress(for: step.path), today: today) {
            saveRevisitPreferences(changed)
        }
    }

    func resetRevisits(path: Path) {
        guard !busy, case .ready(let profile) = launch, profile.selectedPath == path else { return }
        var changed = revisitPreferences
        changed.reset(path: path)
        saveRevisitPreferences(changed)
    }

    /// The small files beside the progress: they belong to the progress that was there before.
    private func clearSideFiles() {
        revisitPreferences = .init()
        if !isSeeded, let url = try? revisitURL(), !PlaceKeeper.remove(url) {
            message = String(localized: "Suggestion preferences could not be cleared. Please try again.")
        }
        if !place.clear() {
            message = String(localized: "Some words you hadn't saved could not be cleared. Please try again.")
        }
    }

    // MARK: Home Screen snapshot

    nonisolated static let widgetAskedKey = "widget.askedSparks"
    /// How often the welcome price was shown, the day it last was, and the day the plans were last closed.
    nonisolated static let offerKeys = [welcomeShownKey, welcomeDayKey, plansClosedKey]
    nonisolated static let welcomeShownKey = "pro.welcomeShown", welcomeDayKey = "pro.welcomeDay", plansClosedKey = "pro.plansClosedDay"

    /// The plans were closed without buying: a quiet week starts. Returns whether to show the welcome
    /// price now, and if so whether it's the last time.
    func plansClosed() -> Bool? {
        guard case .ready(let profile) = launch, purchases.checked, !purchases.hasPro, let today = day(for: profile) else { return nil }
        let defaults = UserDefaults.standard
        defaults.set(today, forKey: Self.plansClosedKey)
        let offer = WelcomeOffer(shown: defaults.integer(forKey: Self.welcomeShownKey),
                                 lastDay: defaults.object(forKey: Self.welcomeDayKey) == nil ? nil : defaults.integer(forKey: Self.welcomeDayKey))
        guard purchases.welcome != nil, purchases.operation == .idle, !purchases.awaitingApproval,
              offer.canFollowPlans(to: profile, today: today) else { return nil }
        defaults.set(offer.shown + 1, forKey: Self.welcomeShownKey)
        defaults.set(today, forKey: Self.welcomeDayKey)
        return offer.isLast
    }
    private static let widgetProgressKey = "widget.progressOptIn.v1"
    private(set) var widgetProgressEnabled = UserDefaults.standard.bool(forKey: "widget.progressOptIn.v1")
    @ObservationIgnored private var lastWidgetSnapshot: WidgetProgressSnapshot?
    @ObservationIgnored private var widgetSaveFailed = false

    private var isSeeded: Bool {
        #if DEBUG
        return DebugSeed.requested != nil
        #else
        return false
        #endif
    }

    var widgetProgressAvailable: Bool {
        !isSeeded && WidgetProgressSnapshot.fileURL() != nil
    }

    /// Every spark on every path, and whether a step was finished today. The widget knows nothing else.
    private func widgetFigures(for profile: Profile, today: Int) -> (sparks: Int, done: Bool) {
        (min(Path.allCases.reduce(0) { $0 + profile.sparks(for: $1) }, WidgetProgressSnapshot.maximumSparks),
         Path.allCases.contains { profile.progress(for: $0).completions.last?.dayOrdinal == today })
    }

    func widgetState(for profile: Profile) -> WidgetCard.State {
        guard let today = day(for: profile) else { return .shortcut }
        let figures = widgetFigures(for: profile, today: today)
        return figures.done ? .done(sparks: figures.sparks) : .waiting(sparks: figures.sparks)
    }

    /// Only with a widget already on the Home Screen, something to show, and no app lock.
    func canOfferWidgetSparks() async -> Bool {
        #if DEBUG
        if ProcessInfo.processInfo.arguments.contains("-widgetOffer") { return true }
        #endif
        guard widgetProgressAvailable, !widgetProgressEnabled, !PrivacyLock.persistedEnabled,
              case .ready(let profile) = launch, (widgetState(for: profile).sparks ?? 0) > 0 else { return false }
        return await Self.hasHomeWidget()
    }

    private nonisolated static func hasHomeWidget() async -> Bool {
        await withCheckedContinuation { continuation in
            // WidgetKit answers on its own queue.
            WidgetCenter.shared.getCurrentConfigurations { @Sendable result in
                let widgets = (try? result.get()) ?? []
                continuation.resume(returning: widgets.contains {
                    $0.kind == WidgetProgressSnapshot.widgetKind && [.systemSmall, .systemMedium].contains($0.family)
                })
            }
        }
    }

    /// The app writes one small derived file; no primary data is ever shared.
    /// A widget can be enabled even with all-zero progress, but never behind app lock.
    func setWidgetProgress(_ enabled: Bool) {
        guard !isSeeded else { return }
        if !enabled {
            disableWidgetProgress()
            return
        }
        guard !busy, !PrivacyLock.persistedEnabled, case .ready = launch, widgetProgressAvailable else {
            message = String(localized: "Progress widgets are unavailable. You can still use the private shortcut.")
            return
        }
        widgetProgressEnabled = true
        UserDefaults.standard.set(true, forKey: Self.widgetProgressKey)
        refreshWidgetProgress()
    }

    /// Also called when the app lock is enabled. Disabling lock does not opt in again.
    func disableWidgetProgress() {
        guard !isSeeded else { return }
        let hadOptIn = widgetProgressEnabled || UserDefaults.standard.bool(forKey: Self.widgetProgressKey)
        widgetProgressEnabled = false
        UserDefaults.standard.removeObject(forKey: Self.widgetProgressKey)
        if !removeWidgetSnapshot(forceReload: hadOptIn) {
            message = String(localized: "The widget could not be cleared. Remove it from your Home Screen and try again.")
        }
    }

    /// Only clears the projection, never progress or the user's preference.
    @discardableResult private func removeWidgetSnapshot(forceReload: Bool = false) -> Bool {
        lastWidgetSnapshot = nil
        guard let url = WidgetProgressSnapshot.fileURL() else {
            if forceReload { WidgetCenter.shared.reloadTimelines(ofKind: WidgetProgressSnapshot.widgetKind) }
            return !forceReload
        }
        let existed = FileManager.default.fileExists(atPath: url.path)
        if existed {
            do { try FileManager.default.removeItem(at: url) }
            catch {
                // A corrupt/empty projection is also safely rendered as generic.
                do { try Data().write(to: url, options: [.atomic, .completeFileProtectionUntilFirstUserAuthentication]) }
                catch {
                    WidgetCenter.shared.reloadTimelines(ofKind: WidgetProgressSnapshot.widgetKind)
                    return false
                }
            }
        }
        if existed || forceReload { WidgetCenter.shared.reloadTimelines(ofKind: WidgetProgressSnapshot.widgetKind) }
        return true
    }

    func refreshWidgetProgress(now: Date = .now) {
        guard !isSeeded else { return }
        if PrivacyLock.persistedEnabled {
            disableWidgetProgress()
            return
        }
        guard widgetProgressEnabled else { _ = removeWidgetSnapshot(); return }
        // Loading is not evidence that history is missing. Leave the last
        // snapshot in place during a normal successful launch.
        if case .loading = launch { return }
        guard case .ready(let profile) = launch,
              let today = day(for: profile, date: now),
              let zone = TimeZone(identifier: profile.timezoneID) else {
            _ = removeWidgetSnapshot(forceReload: true)
            return
        }
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = zone
        let figures = widgetFigures(for: profile, today: today)
        guard let end = calendar.dateInterval(of: .day, for: now)?.end,
              let snapshot = WidgetProgressSnapshot(generatedAt: now, homeDayEndsAt: end, sparks: figures.sparks, doneToday: figures.done),
              let file = WidgetProgressSnapshot.fileURL() else {
            _ = removeWidgetSnapshot(forceReload: true)
            return
        }
        // Bounded freshness, no writes or timeline reload on unrelated journal edits.
        if let last = lastWidgetSnapshot, last.matches(snapshot),
           last.display(at: now) != nil, now.timeIntervalSince(last.generatedAt) < 12 * 60 * 60,
           FileManager.default.fileExists(atPath: file.path) { return }
        do {
            var folder = file.deletingLastPathComponent()
            try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true,
                attributes: [.protectionKey: FileProtectionType.completeUntilFirstUserAuthentication])
            var values = URLResourceValues()
            values.isExcludedFromBackup = true
            try folder.setResourceValues(values)
            let data = try JSONEncoder().encode(snapshot)
            guard data.count <= WidgetProgressSnapshot.maximumBytes else { throw JourneyError.invalidState }
            try data.write(to: file, options: [.atomic, .completeFileProtectionUntilFirstUserAuthentication])
            lastWidgetSnapshot = snapshot
            widgetSaveFailed = false
            WidgetCenter.shared.reloadTimelines(ofKind: WidgetProgressSnapshot.widgetKind)
        } catch {
            // Keep the person's choice: the next saved step or opening tries again. Say it once.
            _ = removeWidgetSnapshot(forceReload: true)
            if message == nil, !widgetSaveFailed {
                message = String(localized: "The progress widget could not be updated. BoldShift will try again.")
            }
            widgetSaveFailed = true
        }
    }

    private func publishProfile(_ profile: Profile) {
        launch = .ready(profile)
        refreshWidgetProgress()
    }

    /// The only activity identity is a saved current-day attempt.
    var activityKey: String? {
        #if DEBUG
        guard DebugSeed.requested == nil else { return nil }
        #endif
        return currentAttemptKey
    }

    var currentAttemptKey: String? {
        guard !PrivacyLock.persistedEnabled, case .ready(let profile) = launch, let today = day(for: profile),
              let attempt = profile.progress(for: profile.selectedPath).attempt, attempt.dayOrdinal == today else { return nil }
        return attempt.activityKey(path: profile.selectedPath)
    }

    var activityReconciliationToken: String {
        if case .loading = launch { return "loading" }
        return activityKey ?? "no-active-step"
    }

    /// A step done today on any path: the reminder has nothing left to say until tomorrow.
    var doneToday: Bool {
        guard case .ready(let profile) = launch, let today = day(for: profile) else { return false }
        return Path.allCases.contains { profile.progress(for: $0).completions.last?.dayOrdinal == today }
    }
    /// Reminder times follow the local clock, but completion is anchored to the
    /// user's saved journey timezone, even when travelling.
    private var reminderQuietUntil: Date? {
        guard doneToday, case .ready(let profile) = launch, let zone = TimeZone(identifier: profile.timezoneID) else { return nil }
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = zone
        return calendar.dateInterval(of: .day, for: .now)?.end
    }
    var reminderState: ReminderState {
        guard case .ready(let profile) = launch, let today = day(for: profile) else { return ReminderState() }
        return ReminderState(doneToday: doneToday, quietUntil: reminderQuietUntil,
                             allowsName: reminders.namesStep && !PrivacyLock.persistedEnabled,
                             step: curriculum?.namedStep(for: profile, today: today, entitled: purchases.hasPro),
                             timezoneID: profile.timezoneID)
    }
    func renewReminders() async {
        #if DEBUG
        guard DebugSeed.requested == nil else { return }
        #endif
        guard case .ready = launch else { return }
        await reminders.renew(reminderState)
    }

    func reconcileStepActivity() async {
        if PrivacyLock.persistedEnabled {
            await stepActivity.reconcile(keeping: nil)
            return
        }
        if case .loading = launch { return }
        #if DEBUG
        guard DebugSeed.requested == nil else { return }
        #endif
        await stepActivity.reconcile(keeping: activityKey)
    }

    /// Explicit opt-in: only the exercise's title and step number appear on the Lock Screen.
    func setStepActivity(_ enabled: Bool, for challenge: Challenge) async {
        #if DEBUG
        guard DebugSeed.requested == nil else { return }
        #endif
        if !enabled {
            await stepActivity.remove()
            return
        }
        let now = Date.now
        guard !busy, case .ready(let profile) = launch, let key = activityKey,
              let attempt = profile.progress(for: profile.selectedPath).attempt,
              attempt.challengeID == challenge.id, profile.selectedPath == challenge.path,
              attempt.dayOrdinal == day(for: profile, date: now),
              next(for: profile) == challenge,
              let zone = TimeZone(identifier: profile.timezoneID) else { return }
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = zone
        guard let expires = calendar.dateInterval(of: .day, for: now)?.end else { return }
        do {
            try await stepActivity.enable(key: key, title: challenge.title, step: challenge.day, expiresAt: expires)
            await reconcileStepActivity()
        } catch {
            message = String(localized: "Live Activities are unavailable. You can still finish your step in BoldShift.")
        }
    }

    private func storageURL() throws -> URL {
        let support = try FileManager.default.url(for: .applicationSupportDirectory, in: .userDomainMask,
                                                  appropriateFor: nil, create: true)
        #if DEBUG
        // A seeded launch uses its own scratch file, so real progress is never touched.
        if let seed = DebugSeed.requested { return support.appendingPathComponent("BoldShift-debug/\(seed.rawValue).json") }
        #endif
        return support.appendingPathComponent("BoldShift/progress.json")
    }

    func load() async {
        guard !busy else { return }
        busy = true
        defer { busy = false }
        launch = .loading
        store = nil
        curriculum = nil
        do {
            guard let url = Bundle.main.url(forResource: "content", withExtension: "json") else {
                throw JourneyError.invalidState
            }
            let loaded = try await Task.detached(priority: .userInitiated) { try Curriculum.load(Data(contentsOf: url)) }.value
            curriculum = loaded
            #if DEBUG
            // A seeded relaunch can verify the exact scratch file just saved
            // by a UI test. It never falls back to a real progress directory.
            if let seed = DebugSeed.requested,
               !ProcessInfo.processInfo.arguments.contains("-preserveSeed") {
                try DebugSeed.write(seed, to: storageURL(), curriculum: loaded)
            }
            #endif
            let page = try place.open(storageURL().deletingLastPathComponent().appendingPathComponent("kept-place.json"))
            #if DEBUG
            // `-askedStep 4`: a friend was asked along for that step yesterday.
            let asked = UserDefaults.standard.integer(forKey: "askedStep")
            if asked > 0 { place.asked(asked) }
            #endif
            let opened: ProgressStore
            do {
                // The first launch after an update may shrink many photos; keep that off the main thread.
                let url = try storageURL()
                opened = try await Task.detached(priority: .userInitiated) {
                    try ProgressStore(url: url, curriculum: loaded)
                }.value
            } catch let error as CocoaError where error.code == .fileReadNoSuchFile {
                launch = .onboarding
                // A settings-only restore is not consent to publish a new profile.
                disableWidgetProgress()
                return
            }
            #if DEBUG
            let enableVariety = DebugSeed.requested == nil
            #else
            let enableVariety = true
            #endif
            if enableVariety, await opened.snapshot().exerciseSeed == nil {
                // Optional: a full disk here must not look like lost progress.
                try? await opened.transaction { $0.enableExerciseVariety(seed: UInt64.random(in: 1...UInt64.max)) }
            }
            let snapshot = await opened.snapshot()
            store = opened
            loadRevisitPreferences()
            // A link or a reminder they just tapped goes first.
            if climbRequest == nil, let page {
                place.tab = page.tab
                if page.step { request(.step) }
            }
            publishProfile(snapshot)
            if await opened.openedSecondCopy {
                if await opened.recoveredMissingPortrait {
                    message = String(localized: "BoldShift opened its second copy. Your profile picture could not be recovered; you can add it again. Check that your last step is there.")
                } else {
                    message = String(localized: "BoldShift's main file couldn't be read, so it opened the second copy it keeps. Check that your last step is there.")
                }
            } else if await opened.legacyPhotoIssues > 0 {
                message = String(localized: "Some older photos could not be migrated. Their original files were kept on this device; new backups include attached photos only.")
            }
        } catch {
            launch = .failed
            refreshWidgetProgress()
        }
    }

    /// Setup without a date: the line, and the first step done or left for later.
    /// With a friend, the step they were asked along for waits beside the climb.
    func finishFirstSession(situation: PracticeSituation, exerciseSeed: UInt64?, line: Int?, variant: Variant,
                            done: Bool, felt: Nerves? = nil, friendStep: Challenge? = nil) async -> Bool {
        await saveSetup { curriculum in
            var profile = try Profile.startingFirstStep(timezoneID: TimeZone.current.identifier, exerciseSeed: exerciseSeed, situation: situation,
                                          line: line, variant: variant, done: done, felt: felt, curriculum: curriculum, now: .now)
            if let friendStep {
                let today = try DayPolicy(timezoneID: profile.timezoneID).ordinal(at: .now)
                try profile.joinFriend(friendStep, path: profile.selectedPath, today: today, entitled: false)
            }
            return profile
        }
    }

    /// Setup for an event.
    func finishEventSetup(plan: EventPlan, exerciseSeed: UInt64?, firstStep: (expected: Nerves?, felt: Nerves?)?) async -> Bool {
        await saveSetup { curriculum in
            try Profile.startingEvent(timezoneID: TimeZone.current.identifier, exerciseSeed: exerciseSeed,
                                      plan: plan, firstStep: firstStep, curriculum: curriculum, now: .now)
        }
    }

    /// Setup and its first step are saved in one write. The win still has to be shown, so the
    /// climb opens with `enterClimb()`; if the app closes before that, nothing is lost.
    private func saveSetup(_ make: (Curriculum) throws -> Profile) async -> Bool {
        guard !busy, case .onboarding = launch, savedSetup == nil, let curriculum else { return false }
        busy = true
        defer { busy = false }
        do {
            let profile = try make(curriculum)
            let opened = try ProgressStore(url: storageURL(), initial: profile, curriculum: curriculum)
            store = opened
            clearSideFiles()
            savedSetup = await opened.snapshot()
            if let day = profile.progress(for: profile.selectedPath).completions.last?.dayOrdinal {
                // The win was shown here, so Climb doesn't celebrate it a second time.
                UserDefaults.standard.set(true, forKey: "climb.firstSparkShown")
                UserDefaults.standard.set("\(profile.selectedPath.rawValue)-\(day)", forKey: "climb.closedCompletion")
                offersReminderOnClimb = true
            }
            return true
        } catch {
            message = String(localized: "Your setup could not be saved. Please try again.")
            return false
        }
    }

    /// The saved profile, also while setup still shows the first win.
    var savedProfile: Profile? {
        if case .ready(let profile) = launch { return profile }
        return savedSetup
    }

    func enterClimb() {
        guard case .onboarding = launch, let savedSetup else { return }
        self.savedSetup = nil
        launch = .ready(savedSetup)
    }
    /// True once, on the first Climb after a first win made during setup.
    func takeReminderOffer() -> Bool {
        defer { offersReminderOnClimb = false }
        return offersReminderOnClimb
    }

    func importOnboardingBackup(_ data: Data) async -> Bool {
        guard !busy, case .onboarding = launch, let curriculum else { return false }
        busy = true
        defer { busy = false }
        do {
            let url = try storageURL()
            try ProgressStore.installBackup(at: url, from: data, curriculum: curriculum)
            let opened = try ProgressStore(url: url, curriculum: curriculum)
            store = opened
            clearSideFiles()
            publishProfile(await opened.snapshot())
            return true
        } catch {
            message = String(localized: "The backup could not be installed. Existing progress has not been replaced.")
            return false
        }
    }

    func eraseLocalData(privacy: PrivacyLock) async {
        guard !busy, !reminders.busy, !privacy.authenticating,
              purchases.operation == .idle else { return }
        switch launch {
        case .ready, .failed: break
        default: return
        }
        busy = true
        defer { busy = false }
        do {
            if let store {
                try await store.eraseLocalData()
            } else {
                try ProgressStore.eraseOwnedFiles(at: storageURL())
            }
            store = nil
            message = nil
            clearSideFiles()
            place.tab = nil
            disableWidgetProgress()
            clearRequest()
            routeHolds.removeAll()
            invalidatePhotoCache()
            reminders.disable()
            reminders.namesStep = true
            for key in ["hapticsEnabled", "soundsEnabled", "climb.closedCompletion", "climb.seenTips", "climb.firstSparkShown", "climb.arrivedStep", "climb.enoughDay", "climb.limitCardSeen", "climb.eventLineSaid", "climb.eventAsked", "backup.lastExport", "reminder.cue", ReminderManager.namesStepKey, ReminderManager.offeredKey, Self.widgetAskedKey] + Self.offerKeys {
                UserDefaults.standard.removeObject(forKey: key)
            }
            privacy.resetAfterErase()
            launch = curriculum == nil ? .failed : .onboarding
            if message == nil, curriculum == nil {
                message = "Local data was erased. Try opening BoldShift again."
            }
        } catch {
            message = String(localized: "Erasure did not finish. Some recovery copies or memory photos may have been deleted. Your active progress was not intentionally replaced. Try again.")
        }
    }

    func recover(_ backup: Data) async -> Bool {
        guard !busy, case .failed = launch, let curriculum else { return false }
        busy = true
        defer { busy = false }
        do {
            let url = try storageURL()
            _ = try ProgressStore.recoverDamagedPrimary(at: url, from: backup, curriculum: curriculum)
            let opened = try ProgressStore(url: url, curriculum: curriculum)
            store = opened
            clearSideFiles()
            publishProfile(await opened.snapshot())
            return true
        } catch {
            message = String(localized: "Recovery could not complete. The original file has not been silently reset.")
            return false
        }
    }

    /// What a step on the path they're on is called, finished or next.
    func stepTitle(_ number: Int, profile: Profile) -> String? {
        curriculum?.resolved(profile: profile, path: profile.selectedPath, day: number)?.title
    }

    func day(for profile: Profile, date: Date = .now) -> Int? {
        try? DayPolicy(timezoneID: profile.timezoneID).ordinal(at: date)
    }

    /// Render the stored civil day in the user's saved home timezone.
    func date(for profile: Profile, day: Int) -> Date? {
        try? DayPolicy(timezoneID: profile.timezoneID).date(for: day)
    }

    func formattedDate(for profile: Profile, day: Int) -> String? {
        guard let date = date(for: profile, day: day),
              let zone = TimeZone(identifier: profile.timezoneID) else { return nil }
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = zone
        var style = Date.FormatStyle(date: .long, time: .omitted)
        style.calendar = calendar
        style.timeZone = zone
        return date.formatted(style)
    }

    func next(for profile: Profile) -> Challenge? {
        let path = profile.selectedPath
        return curriculum?.resolved(profile: profile, path: path, day: profile.progress(for: path).completedCount + 1)
    }

    @discardableResult
    private func apply(_ change: @escaping @Sendable (inout Profile) throws -> Void) async -> Bool {
        guard !busy, let store else { return false }
        busy = true
        defer { busy = false }
        return await commit(change, to: store)
    }

    /// Paid off-climb actions use the same operation boundary as journey actions.
    /// Acquire it before StoreKit can suspend, so a restore, erase, path switch,
    /// stop, or second tap cannot overtake the action on a different profile.
    private func applyWithVerifiedAccess(verify: Bool = true,
                                         _ change: @escaping @Sendable (inout Profile, Bool) throws -> Void) async -> Bool {
        guard !busy, !Task.isCancelled, case .ready = launch, let store else { return false }
        busy = true
        defer { busy = false }
        // Refresh verifies and publishes current grants, including an expiry or refund.
        let grants: [ProGrant] = verify ? await purchases.refresh() : []
        guard !Task.isCancelled else { return false }
        return await commit({ profile in
            // Recheck cancellation and the signed grant's expiry at the mutation boundary.
            try Task.checkCancellation()
            try change(&profile, grants.contains { $0.allowsAccess(at: .now) })
        }, to: store)
    }

    private func commit(_ change: @escaping @Sendable (inout Profile) throws -> Void, to store: ProgressStore) async -> Bool {
        do {
            try await store.transaction(change)
            publishProfile(await store.snapshot())
            return true
        } catch is CancellationError {
            return false
        } catch JourneyError.alreadyCompletedToday {
            message = String(localized: "You have already completed a step today.")
        } catch JourneyError.invalidCompletion {
            message = String(localized: "This attempt is no longer current. Choose a version and start again.")
        } catch JourneyError.locked {
            message = String(localized: "This action requires BoldShift Pro.")
        } catch JourneyError.checkInTooSoon {
            message = String(localized: "You can check in again seven days after your last check-in.")
        } catch JourneyError.practiceLimit {
            message = String(localized: "Your saved practice history is full. Remove an entry before adding another.")
        } catch {
            message = String(localized: "Your change could not be saved. Your previous progress is safe.")
        }
        return false
    }

    func addBraveMoment(path: Path, kind: BraveMoment.Kind?, text: String) async -> Bool {
        await apply { profile in
            let day = try DayPolicy(timezoneID: profile.timezoneID).ordinal(at: .now)
            try profile.addBraveMoment(path: path, kind: kind, text: text, today: day)
        }
    }
    func removeBraveMoment(id: UUID) async {
        await apply { try $0.removeBraveMoment(id: id) }
    }
    func plantFlag(path: Path, camp: Int, words: String) async -> Bool {
        await apply { try $0.plantFlag(path: path, camp: camp, words: words) }
    }
    func removeFlag(path: Path, camp: Int) async -> Bool {
        await apply { try $0.removeFlag(path: path, camp: camp) }
    }
    /// Today or yesterday counts as the end of the run; see `Profile.daysInARow`.
    func daysInARow(for profile: Profile, date: Date = .now) -> Int {
        day(for: profile, date: date).map { profile.daysInARow(today: $0) } ?? 0
    }
    /// Pro is checked again here, against verified purchases, when there's already one waiting.
    func joinFriend(_ step: Challenge, path: Path) async -> UUID? {
        guard case .ready(let profile) = launch else { return nil }
        let id = UUID()
        let added = await applyWithVerifiedAccess(verify: !profile.canJoinFriend(entitled: false)) { profile, entitled in
            let day = try DayPolicy(timezoneID: profile.timezoneID).ordinal(at: .now)
            try profile.joinFriend(step, path: path, today: day, entitled: entitled, id: id)
        }
        return added ? id : nil
    }
    func addOwnChallenge(kind: PersonalPractice.Kind, words: String, path: Path) async -> UUID? {
        guard case .ready(let profile) = launch else { return nil }
        let id = UUID()
        let added = await applyWithVerifiedAccess(verify: !profile.canAddChallenge(entitled: false)) { profile, entitled in
            let day = try DayPolicy(timezoneID: profile.timezoneID).ordinal(at: .now)
            try profile.addOwnChallenge(kind: kind, words: words, path: path, today: day, entitled: entitled, id: id)
        }
        return added ? id : nil
    }
    func startOwnChallenge(id: UUID) async -> Bool {
        await apply { profile in
            let day = try DayPolicy(timezoneID: profile.timezoneID).ordinal(at: .now)
            try profile.startOwnChallenge(id: id, today: day)
        }
    }
    func guessOwnChallenge(id: UUID, _ guess: Nerves) async { await apply { try $0.guessOwnChallenge(id: id, guess) } }
    func putBackOwnChallenge(id: UUID) async { await apply { try $0.putBackOwnChallenge(id: id) } }
    func finishOwnChallenge(id: UUID, felt: Nerves?) async -> Bool {
        await apply { profile in
            let day = try DayPolicy(timezoneID: profile.timezoneID).ordinal(at: .now)
            try profile.finishOwnChallenge(id: id, felt: felt, path: profile.selectedPath, today: day)
        }
    }
    @discardableResult func removeOwnChallenge(id: UUID) async -> Bool { await apply { try $0.removeOwnChallenge(id: id) } }
    func pickNextExercise(_ challenge: Challenge) async -> Bool {
        guard let curriculum else { return false }
        return await apply { try $0.pickNextExercise(path: challenge.path, id: challenge.id, curriculum: curriculum) }
    }
    func recordSkillCheckIn(path: Path, ease: SkillEase) async -> Bool {
        await apply { profile in
            let day = try DayPolicy(timezoneID: profile.timezoneID).ordinal(at: .now)
            try profile.recordSkillCheckIn(path: path, ease: ease, today: day)
        }
    }
    func removeSkillCheckIn(id: UUID) async {
        await apply { try $0.removeSkillCheckIn(id: id) }
    }

    @discardableResult func select(_ path: Path) async -> Bool {
        let entitled = purchases.hasPro
        return await apply { try $0.switchPath(to: path, entitled: entitled) }
    }

    /// Daily time from You: which version each step suggests first.
    func setPreference(_ preference: StartingPreference) async {
        await apply { $0.preference = preference }
    }

    /// "Show me the other exercise" on the step page; the choice is kept until the step is started.
    /// Saves the plan only; going to its path is a second, separate choice (`select`).
    func addEvent(situation: PracticeSituation, worry: EventWorry?, on day: Int?) async -> Bool {
        guard let curriculum else { return false }
        return await apply { profile in
            let today = try DayPolicy(timezoneID: profile.timezoneID).ordinal(at: .now)
            try profile.addEvent(situation: situation, worry: worry, eventDay: day, today: today, curriculum: curriculum)
        }
    }
    /// The event's steps once more, off the climb.
    func startRepeat(situation: PracticeSituation, worry: EventWorry?, on day: Int?) async -> Bool {
        guard let curriculum else { return false }
        return await applyWithVerifiedAccess { profile, entitled in
            let today = try DayPolicy(timezoneID: profile.timezoneID).ordinal(at: .now)
            try profile.startRepeat(situation: situation, worry: worry, eventDay: day, today: today, entitled: entitled, curriculum: curriculum)
        }
    }
    func startPreparation(situation: PracticeSituation, worry: EventWorry?, length: PreparationLength) async -> Bool {
        guard let curriculum else { return false }
        return await applyWithVerifiedAccess { profile, entitled in
            let today = try DayPolicy(timezoneID: profile.timezoneID).ordinal(at: .now)
            try profile.startPreparation(situation: situation, worry: worry, length: length,
                                         today: today, entitled: entitled, curriculum: curriculum)
        }
    }
    func finishRepeatStep(_ plan: RepeatPlan, step: Int) async -> Bool {
        #if DEBUG
        if isSeeded, !repeatSaveFailureInjected, ProcessInfo.processInfo.arguments.contains("-failRepeatSaveOnce") {
            repeatSaveFailureInjected = true
            return false
        }
        #endif
        return await applyWithVerifiedAccess { profile, entitled in
            let today = try DayPolicy(timezoneID: profile.timezoneID).ordinal(at: .now)
            try profile.finishRepeatStep(id: plan.id, step: step, today: today, entitled: entitled)
        }
    }
    func stopRepeat(_ plan: RepeatPlan) async -> Bool {
        await apply { profile in
            let today = try DayPolicy(timezoneID: profile.timezoneID).ordinal(at: .now)
            try profile.stopRepeat(id: plan.id, today: today)
        }
    }
    /// A new day for the event, or none yet. The steps still to do are chosen again.
    func moveEvent(to day: Int?) async -> Bool {
        guard let curriculum else { return false }
        return await apply { profile in
            let today = try DayPolicy(timezoneID: profile.timezoneID).ordinal(at: .now)
            try profile.moveEvent(to: day, today: today, curriculum: curriculum)
        }
    }
    func closeEvent(_ outcome: EventOutcome) async -> Bool { await apply { try $0.closeEvent(outcome) } }
    /// Days without a step make the plan shorter. Nothing is written when it still fits.
    func refitEvent(for profile: Profile, today: Int) async {
        guard !busy, let curriculum, curriculum.refittedEvent(of: profile, today: today) != nil else { return }
        await apply { $0.refitEvent(today: today, curriculum: curriculum) }
    }
    func swapNextExercise(path: Path) async {
        guard let curriculum else { return }
        await apply { try $0.swapNextExercise(path: path, curriculum: curriculum) }
    }

    private func journeyAction(_ challenge: Challenge,
                               _ action: @escaping @Sendable (inout PathProgress, _ day: Int, _ entitled: Bool, _ oneMore: Bool) throws -> Void) async -> Bool {
        // Acquire the operation boundary BEFORE awaiting StoreKit. A second
        // tap, restore or path switch cannot overtake an in-flight action.
        guard !busy, let store, let curriculum, curriculum.contains(challenge) else { return false }
        busy = true
        defer { busy = false }
        let grants = challenge.day > 7 ? await purchases.verifiedGrants() : []
        guard !Task.isCancelled else { return false }
        return await commit({ profile in
            guard profile.selectedPath == challenge.path,
                  curriculum.resolved(profile: profile, path: challenge.path, day: challenge.day) == challenge else { throw JourneyError.unavailable }
            let day = try DayPolicy(timezoneID: profile.timezoneID).ordinal(at: .now)
            let entitled = grants.contains { $0.allowsAccess(at: .now) }
            let oneMore = profile.hasOneMore(on: challenge.path, today: day)
            try profile.mutate(challenge.path) { progress in try action(&progress, day, entitled, oneMore) }
        }, to: store)
    }

    /// True once the step is saved; on failure `message` explains and progress is unchanged.
    @discardableResult
    func begin(_ challenge: Challenge, variant: Variant, expected: Nerves? = nil) async -> Bool {
        // UI tests can exercise the same link without actually starting an
        // ActivityKit activity on the shared simulator.
        let activityID: UUID
        #if DEBUG
        let arguments = ProcessInfo.processInfo.arguments
        if DebugSeed.requested != nil, let index = arguments.firstIndex(of: "-activityTestID"),
           arguments.indices.contains(index + 1), let value = UUID(uuidString: arguments[index + 1]) {
            activityID = value
        } else { activityID = UUID() }
        #else
        activityID = UUID()
        #endif
        return await journeyAction(challenge) { progress, day, entitled, oneMore in
            try progress.begin(challenge, variant: variant, today: day, entitled: entitled, oneMore: oneMore, expected: expected, activityID: activityID)
        }
    }

    /// The answer to "How nervous are you?", given once the step has begun.
    /// What they took from the step's lesson.
    func chooseLine(_ choice: Int, for challenge: Challenge) async {
        guard let curriculum else { return }
        await apply { try $0.chooseLine(choice, for: challenge, curriculum: curriculum) }
    }

    func recordGuess(_ challenge: Challenge, _ guess: Nerves) async {
        await apply { profile in
            try profile.mutate(challenge.path) { try $0.recordGuess(challengeID: challenge.id, guess) }
        }
    }

    /// A photo, a note or both, added to a step that is already saved.
    func addMemory(path: Path, id: Int, note: String, photo: Data?) async -> Bool {
        guard !busy, let store else { return false }
        busy = true
        defer { busy = false }
        do {
            try await store.transactionWithPhoto(photo) { profile, photoID in
                try profile.mutate(path) { progress in
                    if !note.isEmpty { try progress.reflect(challengeID: id, note: note) }
                    if let photoID { try progress.attachPhoto(challengeID: id, photoID: photoID) }
                }
            }
            publishProfile(await store.snapshot())
            return true
        } catch { return false }
    }

    /// Publish completion, rating, reflection and photo reference together or not at all.
    @discardableResult
    func complete(_ challenge: Challenge, rating: DifficultyRating? = nil, felt: Nerves? = nil,
                  note: String = "", photo: Data? = nil) async -> Bool {
        guard !busy, let store, let curriculum, curriculum.contains(challenge) else { return false }
        busy = true
        defer { busy = false }
        let grants = challenge.day > 7 ? await purchases.verifiedGrants() : []
        guard !Task.isCancelled else { return false }
        do {
            try await store.transactionWithPhoto(photo) { profile, photoID in
                guard profile.selectedPath == challenge.path,
                      curriculum.resolved(profile: profile, path: challenge.path, day: challenge.day) == challenge else { throw JourneyError.unavailable }
                let day = try DayPolicy(timezoneID: profile.timezoneID).ordinal(at: .now)
                let entitled = grants.contains { $0.allowsAccess(at: .now) }
                try profile.mutate(challenge.path) { progress in
                    guard try progress.complete(challenge, today: day, entitled: entitled) else { throw JourneyError.invalidCompletion }
                    if let rating { try progress.rate(challengeID: challenge.id, rating: rating) }
                    if let felt { try progress.recordNerves(challengeID: challenge.id, felt: felt) }
                    if !note.isEmpty { try progress.reflect(challengeID: challenge.id, note: note) }
                    if let photoID { try progress.attachPhoto(challengeID: challenge.id, photoID: photoID) }
                }
            }
            publishProfile(await store.snapshot())
            return true
        } catch JourneyError.reflectionTooLong {
            message = String(localized: "This reflection is too long. Shorten it and try again.")
        } catch {
            message = String(localized: "Your step could not be saved. Your previous progress is safe.")
        }
        return false
    }

    /// Name, goal and picture from You. The words are checked here so nothing else can store a longer one.
    func setPerson(name: String, goal: String, portrait: ProgressStore.PortraitChange) async -> Bool {
        guard !busy, let store else { return false }
        busy = true
        defer { busy = false }
        do {
            try await store.setPerson(name: name, goal: goal, portrait: portrait)
            publishProfile(await store.snapshot())
            return true
        } catch {
            return false
        }
    }

    func deferAttempt(path: Path) async {
        await apply { profile in
            guard profile.selectedPath == path else { throw JourneyError.unavailable }
            try profile.mutate(path) { $0.deferAttempt() }
        }
    }

    func reflect(path: Path, id: Int, note: String, mood: ReflectionMood? = nil) async -> Bool {
        guard !busy, let store else { return false }
        busy = true
        defer { busy = false }
        do {
            try await store.transaction { profile in
                try profile.mutate(path) { try $0.reflect(challengeID: id, note: note, mood: mood) }
            }
            publishProfile(await store.snapshot())
            return true
        } catch JourneyError.reflectionTooLong {
            message = String(localized: "This reflection is too long. Shorten it and try again.")
        } catch {
            message = String(localized: "Your reflection could not be saved. Your previous progress is safe.")
        }
        return false
    }

    func retainedRecoveryFiles() async throws -> [RetainedRecoveryFile] {
        guard let store else { throw JourneyError.unavailable }
        return try await store.retainedRecoveryFiles()
    }

    /// Restores a kept copy through the normal restore, so the current progress is kept too.
    func restoreRetainedCopy(id: UUID) async -> Bool {
        guard let store, !busy else { return false }
        busy = true
        defer { busy = false }
        do {
            let outcome = try await store.restoreRetainedCopy(id: id)
            await publishRestore(outcome, from: store)
            return true
        } catch {
            message = String(localized: "This copy couldn't be restored. Your progress is unchanged.")
            return false
        }
    }

    func removeRetainedRecoveryFile(id: UUID) async throws {
        guard !busy, let store else { throw JourneyError.unavailable }
        busy = true
        defer { busy = false }
        try await store.removeRetainedRecoveryFile(id: id)
    }

    func exportBackup() async throws -> Data {
        guard let store, !busy else { throw JourneyError.unavailable }
        return try await store.exportBackup()
    }

    func restoreBackup(_ data: Data) async -> Bool {
        guard let store, !busy else { return false }
        busy = true
        defer { busy = false }
        do {
            let outcome = try await store.restoreBackup(data)
            await publishRestore(outcome, from: store)
            return true
        } catch {
            message = String(localized: "This backup could not be restored. Your previous progress is safe.")
            return false
        }
    }

    private func publishRestore(_ outcome: RestoreOutcome, from store: ProgressStore) async {
        await stepActivity.reconcile(keeping: nil)
        invalidatePhotoCache()
        clearSideFiles()
        publishProfile(await store.snapshot())
        if outcome.unavailablePhotoCount > 0 {
            message = String(localized: "Progress was restored. Some photos in that local copy are unavailable. Their references and remaining files were kept.")
        } else if outcome.retainedLocalManifest {
            message = String(localized: "Backup restored. A portable copy of the previous data could not be made, so its progress and local photo references were retained on this device.")
        }
    }

    // MARK: Step photos

    /// Memory photos are immutable files referenced by the authoritative completion.
    private let photoCache: NSCache<NSString, UIImage> = {
        let cache = NSCache<NSString, UIImage>()
        cache.totalCostLimit = 32 * 1024 * 1024
        return cache
    }()

    private let photoDecoder = PhotoPreviewDecoder()
    private var photoEpoch = UUID()

    private func invalidatePhotoCache() {
        photoEpoch = UUID()
        photoCache.removeAllObjects()
    }

    func photoKey(path: Path, id: Int, pixels: Int) -> PhotoPreviewKey? {
        guard case .ready(let profile) = launch,
              let photoID = profile.progress(for: path).completions.first(where: { $0.challengeID == id })?.photoID else { return nil }
        return PhotoPreviewKey(id: photoID, pixels: pixels, epoch: photoEpoch)
    }

    func photo(for key: PhotoPreviewKey, path: Path, challengeID: Int) async -> UIImage? {
        await photo(for: key) { self.photoKey(path: path, id: challengeID, pixels: key.pixels) }
    }

    /// Their own picture on You.
    func portraitKey(pixels: Int) -> PhotoPreviewKey? {
        guard case .ready(let profile) = launch, let id = profile.person.photoID else { return nil }
        return PhotoPreviewKey(id: id, pixels: pixels, epoch: photoEpoch)
    }
    func portrait(for key: PhotoPreviewKey) async -> UIImage? {
        await photo(for: key) { self.portraitKey(pixels: key.pixels) }
    }

    /// `current` is asked again after decoding: a picture changed meanwhile is never shown.
    private func photo(for key: PhotoPreviewKey, current: () -> PhotoPreviewKey?) async -> UIImage? {
        guard !Task.isCancelled, key == current(),
              let primary = try? storageURL() else { return nil }
        let cacheKey = "\(key.id)-\(key.pixels)-\(key.epoch)" as NSString
        if let cached = photoCache.object(forKey: cacheKey) { return cached }
        guard let decoded = await photoDecoder.load(key, beside: primary), !Task.isCancelled,
              key == current() else { return nil }
        let thumbnail = decoded.image
        let image = UIImage(cgImage: thumbnail)
        photoCache.setObject(image, forKey: cacheKey, cost: thumbnail.bytesPerRow * thumbnail.height)
        return image
    }

    func photoSteps(path: Path, in completions: [Completion]) -> [Completion] {
        completions.reversed().filter { $0.photoID != nil }
    }

    @discardableResult func rate(path: Path, id: Int, rating: DifficultyRating) async -> Bool {
        await apply { profile in try profile.mutate(path) { try $0.rate(challengeID: id, rating: rating) } }
    }
}

/// The key changes when a different attachment or restored profile is shown.
struct PhotoPreviewKey: Equatable, Sendable {
    let id: UUID
    let pixels: Int
    let epoch: UUID
}

/// CGImage is an immutable Core Graphics bitmap. Only that immutable value
/// crosses the actor boundary; UIKit images and cache publication stay on main.
private struct DecodedPhoto: @unchecked Sendable {
    let image: CGImage
}
private actor PhotoPreviewDecoder {
    func load(_ key: PhotoPreviewKey, beside primary: URL) -> DecodedPhoto? {
        guard !Task.isCancelled,
              let image = ProgressStore.photoPreview(id: key.id, beside: primary, pixels: key.pixels),
              !Task.isCancelled else { return nil }
        return DecodedPhoto(image: image)
    }
}

#if DEBUG
/// Debug builds only: launch straight into a moment instead of editing `progress.json` by hand.
/// Pass `-seed <name>` as a launch argument (Xcode scheme, or `xcrun simctl launch <device>
/// com.dantopspin.boldshift -seed summit`). Each launch rebuilds the state from scratch in
/// `Application Support/BoldShift-debug/`, using the app's own progress methods so the file is valid.
enum DebugSeed: String, CaseIterable {
    /// No progress yet: onboarding.
    case fresh
    /// Set up, nothing done yet: finishing the first step lights the spark and offers a reminder.
    case firstStep
    /// Three steps done, the last one yesterday: an ordinary day.
    case ready
    /// A finished teaching choice, followed by a step without a chosen response.
    case lessonReview
    /// A partially completed program, for Pro-expiration and retained-history checks.
    case preparation
    /// Seven steps done without Pro: the Camp 1 free limit (mockup 34).
    case campLimit
    /// Six steps done and a note on step 2: the next step reaches Camp 1 and echoes the note.
    case campEve
    /// Four steps done, the last ten days ago: welcome back (mockup 35).
    case welcomeBack
    /// 24 and 45 steps done, to see the climb's forest and snow. Without Pro both show the locked card.
    case forest, snow
    /// A presentation in five days, today and yesterday (boards 145, 148 and 149).
    case event, eventDay, eventAfter
    /// A job interview in five days, two steps in.
    case interview
    /// Seven steps done on Public speaking without Pro, now on Social: a presentation needs Pro (board 153).
    case speakingLimit
    /// All sixty steps done: the summit (mockup 36).
    case summit
    /// The summit of Public speaking, one step into the interview steps again. Doing them needs Pro.
    case again
    /// Six earned steps, one older than a month and five in the current week.
    case growthRecap
    /// Five steps on Assertiveness, the last two easier than guessed, and a goal on You (board 161).
    case boundary
    /// The day they arrived, with the first step just done during setup (board 263).
    case firstDay
    /// An ordinary day with one of their own waiting beside the trail (board 174).
    case own
    /// Both free paths begun, so the third comes with Pro; and all three begun, after Pro ended.
    case twoPaths, threePaths
    /// An unreadable file: the "couldn't open your climb" recovery screen.
    case recovery

    static var requested: DebugSeed? {
        let arguments = ProcessInfo.processInfo.arguments
        guard let index = arguments.firstIndex(of: "-seed"), arguments.indices.contains(index + 1) else { return nil }
        return DebugSeed(rawValue: arguments[index + 1])
    }

    static func write(_ seed: DebugSeed, to url: URL, curriculum: Curriculum) throws {
        // Per-day screen flags from earlier runs would hide moments (a closed completion card,
        // a glide already played), so every seeded launch starts from a clean slate.
        for key in ["climb.closedCompletion", "climb.arrivedStep", "climb.enoughDay", "climb.limitCardSeen", "climb.eventLineSaid", "climb.eventAsked", "climb.firstSparkShown", ReminderManager.offeredKey, AppModel.widgetAskedKey] + AppModel.offerKeys { UserDefaults.standard.removeObject(forKey: key) }
        let files = FileManager.default
        try? files.removeItem(at: url.deletingLastPathComponent())
        try files.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        if seed == .fresh { return }
        if seed == .recovery {
            try Data("not a BoldShift file".utf8).write(to: url)
            return
        }
        let (steps, lastDaysAgo): (Int, Int) = switch seed {
        case .fresh, .recovery, .firstDay, .ready, .own, .twoPaths, .threePaths, .event, .interview, .eventDay, .eventAfter: (3, 1)
        case .lessonReview: (2, 1)
        case .preparation: (0, 1)
        case .firstStep: (0, 1)
        case .campLimit, .speakingLimit: (7, 1)
        case .campEve: (6, 1)
        case .welcomeBack: (4, 10)
        case .forest: (24, 1)
        case .snow: (45, 1)
        case .summit, .again: (60, 1)
        case .growthRecap: (6, 0)
        case .boundary: (5, 1)
        }
        let timezone = TimeZone.current.identifier
        let today = try DayPolicy(timezoneID: timezone).ordinal(at: .now)
        if seed == .firstDay {
            let profile = try Profile.startingFirstStep(timezoneID: timezone, exerciseSeed: 7, situation: .conversation, line: 0, variant: .standard,
                                                        done: true, felt: .little, curriculum: curriculum, now: .now)
            UserDefaults.standard.set(true, forKey: "climb.firstSparkShown")
            UserDefaults.standard.set("\(profile.selectedPath.rawValue)-\(today)", forKey: "climb.closedCompletion")
            _ = try ProgressStore(url: url, initial: profile, curriculum: curriculum)
            return
        }
        if [.event, .interview, .eventDay, .eventAfter].contains(seed) {
            let early = seed == .event || seed == .interview
            let start = today - (early ? 2 : seed == .eventDay ? 5 : 6)
            guard let plan = curriculum.eventPlan(situation: seed == .interview ? .interview : .presentation, worry: .judged,
                                                  eventDay: start + (early ? 7 : 5), today: start) else { throw JourneyError.invalidState }
            var profile = try Profile.startingEvent(timezoneID: timezone, exerciseSeed: 7, plan: plan, firstStep: (.quite, .little),
                                                    curriculum: curriculum, now: DayPolicy(timezoneID: timezone).date(for: start))
            for day in 2...(early ? 2 : 5) {
                guard let step = curriculum.resolved(profile: profile, path: plan.path, day: day) else { throw JourneyError.invalidState }
                try profile.mutate(plan.path) {
                    try $0.begin(step, variant: .standard, today: start + day - 1, entitled: false)
                    try $0.complete(step, today: start + day - 1, entitled: false)
                }
            }
            _ = try ProgressStore(url: url, initial: profile, curriculum: curriculum)
            return
        }
        let extra: [Path] = seed == .twoPaths ? [.speaking] : seed == .threePaths ? [.speaking, .assertiveness] : []
        let path: Path = seed == .speakingLimit || seed == .again ? .speaking : seed == .boundary ? .assertiveness : .social
        var profile = try Profile(timezoneID: timezone, selectedPath: seed == .boundary || seed == .again ? path : .social, preference: .standard)
        for other in extra {
            guard let first = curriculum.challenge(path: other, day: 1) else { throw JourneyError.invalidState }
            try profile.mutate(other) {
                try $0.begin(first, variant: .standard, today: today - 5, entitled: true)
                _ = try $0.complete(first, today: today - 5, entitled: true)
            }
        }
        // "-goal conversation": what they picked in onboarding.
        profile.preferredSituation = UserDefaults.standard.string(forKey: "goal").flatMap(PracticeSituation.init(rawValue:))
        if seed == .boundary { try profile.setPerson(Person(goal: "Speaking up in meetings")) }
        try profile.mutate(path) { progress in
            for day in stride(from: 1, through: steps, by: 1) {
                guard let challenge = curriculum.challenge(path: path, day: day) else { throw JourneyError.invalidState }
                // One step a day, ending `lastDaysAgo` days before today.
                let on = seed == .growthRecap && day == 1 ? today - 40 : today - lastDaysAgo - (steps - day)
                let variant: Variant = seed == .growthRecap
                    ? [.standard, .gentle, .alternative, .standard, .gentle, .standard][day - 1]
                    : .standard
                // The recap seed also answers the before and after questions: two better, one harder, one the same.
                let guesses: [(Nerves, Nerves)?] = [nil, (.quite, .little), nil, (.little, .quite), (.very, .calm), (.little, .little)]
                let answers = seed == .growthRecap ? guesses[day - 1] : seed == .boundary && day > 3 ? (.quite, .little) : nil
                try progress.begin(challenge, variant: variant, today: on, entitled: true, expected: answers?.0)
                _ = try progress.complete(challenge, today: on, entitled: true)
                if let answers { try progress.recordNerves(challengeID: challenge.id, felt: answers.1) }
                // Explicit ratings include an older hard response and an unrated private step.
                if seed == .growthRecap {
                    let ratings: [DifficultyRating?] = [.hard, .right, nil, .hard, .right, .easy]
                    if let rating = ratings[day - 1] { try progress.rate(challengeID: challenge.id, rating: rating) }
                }
                if seed == .summit { try? progress.rate(challengeID: challenge.id, rating: .right) }
                if seed == .campEve && day == 1 { try progress.recordNerves(challengeID: challenge.id, felt: .quite) }
                if seed == .campEve && day == 2 {
                    try? progress.reflect(challengeID: challenge.id, note: "My voice shook, but I said hello first.", mood: nil)
                }
            }
        }
        if seed == .lessonReview {
            guard let first = curriculum.challenge(path: path, day: 1) else { throw JourneyError.invalidState }
            try profile.chooseLine(1, for: first, curriculum: curriculum)
        }
        if seed == .preparation {
            try profile.startPreparation(situation: .interview, worry: .questions, length: .fourteen,
                                         today: today - 1, entitled: true, curriculum: curriculum)
            guard let plan = profile.openRepeat(today: today - 1), let first = plan.stepIDs.first else { throw JourneyError.invalidState }
            try profile.finishRepeatStep(id: plan.id, step: first, today: today - 1, entitled: true)
        }
        if seed == .again {
            try profile.startRepeat(situation: .interview, worry: .questions, eventDay: today + 6, today: today - 1, entitled: true, curriculum: curriculum)
            if let plan = profile.repeatPlans.last {
                try profile.finishRepeatStep(id: plan.id, step: plan.stepIDs[0], today: today - 1, entitled: true)
            }
        }
        if seed == .own {
            try profile.addOwnChallenge(kind: .call, words: "the landlord", path: path, today: today - 1, entitled: false)
        }
        _ = try ProgressStore(url: url, initial: profile, curriculum: curriculum)
    }
}
#endif
