import SwiftUI
import Observation

@main
struct BoldShiftApp: App {
    @State private var model = AppModel()
    @Environment(\.scenePhase) private var scenePhase
    init() { BrandAppearance.apply() }
    var body: some Scene {
        WindowGroup {
            PrivacyGate(model: model)
                .preferredColorScheme(.light)
                .task { await model.purchases.monitor() }
                .task(id: scenePhase) {
                    if scenePhase == .active { await model.purchases.refresh() }
                }
        }
    }
}

@MainActor @Observable
final class AppModel {
    enum Launch {
        case loading, onboarding, ready(Profile), failed
    }
    let purchases = PurchaseManager()
    let reminders = ReminderManager()
    private(set) var launch: Launch = .loading
    private(set) var curriculum: Curriculum?
    private(set) var busy = false
    var message: String?
    @ObservationIgnored private var store: ProgressStore?

    private func storageURL() throws -> URL {
        try FileManager.default.url(for: .applicationSupportDirectory, in: .userDomainMask,
                                    appropriateFor: nil, create: true)
            .appendingPathComponent("BoldShift/progress.json")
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
            let loaded = try Curriculum.load(Data(contentsOf: url))
            curriculum = loaded
            do {
                let opened = try ProgressStore(url: storageURL(), curriculum: loaded)
                let snapshot = await opened.snapshot()
                // A completed store open must publish its state even if the root
                // view disappears behind the privacy cover during the await.
                store = opened
                launch = .ready(snapshot)
            } catch let error as CocoaError where error.code == .fileReadNoSuchFile {
                launch = .onboarding
            }
        } catch {
            launch = .failed
        }
    }

    func finishOnboarding(path: Path, situation: PracticeSituation?, preference: StartingPreference) async {
        guard !busy, case .onboarding = launch, let curriculum else { return }
        busy = true
        defer { busy = false }
        do {
            let profile = try Profile(timezoneID: TimeZone.current.identifier, selectedPath: path,
                                      preference: preference, preferredSituation: situation)
            let opened = try ProgressStore(url: storageURL(), initial: profile, curriculum: curriculum)
            store = opened
            let snapshot = await opened.snapshot()
            launch = .ready(snapshot)
        } catch {
            message = String(localized: "Your setup could not be saved. Please try again.")
        }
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
            launch = .ready(await opened.snapshot())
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
            reminders.disable()
            for key in ["hapticsEnabled", "climb.closedCompletion", "climb.seenTips", "climb.firstSparkShown", "climb.arrivedStep"] {
                UserDefaults.standard.removeObject(forKey: key)
            }
            privacy.resetAfterErase()
            launch = curriculum == nil ? .failed : .onboarding
            message = curriculum == nil
                ? "Local data was erased. Try opening BoldShift again."
                : nil
        } catch {
            message = String(localized: "Erasure did not finish. Some recovery copies may have been deleted. Your active progress was not intentionally replaced. Try again.")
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
            launch = .ready(await opened.snapshot())
            return true
        } catch {
            message = String(localized: "Recovery could not complete. The original file has not been silently reset.")
            return false
        }
    }

    func day(for profile: Profile, date: Date = .now) -> Int? {
        try? DayPolicy(timezoneID: profile.timezoneID).ordinal(at: date)
    }

    func next(for profile: Profile) -> Challenge? {
        let path = profile.selectedPath
        return curriculum?.challenge(path: path, day: profile.progress(for: path).completedCount + 1)
    }

    @discardableResult
    private func apply(_ change: @escaping @Sendable (inout Profile) throws -> Void) async -> Bool {
        guard !busy, let store else { return false }
        busy = true
        defer { busy = false }
        return await commit(change, to: store)
    }

    private func commit(_ change: @escaping @Sendable (inout Profile) throws -> Void, to store: ProgressStore) async -> Bool {
        do {
            try await store.transaction(change)
            launch = .ready(await store.snapshot())
            return true
        } catch JourneyError.alreadyCompletedToday {
            message = String(localized: "You have already completed a step today.")
        } catch JourneyError.invalidCompletion {
            message = String(localized: "This attempt is no longer current. Choose a version and start again.")
        } catch JourneyError.locked {
            message = String(localized: "You have completed the free journey steps.")
        } catch JourneyError.checkInTooSoon {
            message = String(localized: "You can check in again seven days after your last check-in.")
        } catch JourneyError.practiceLimit {
            message = String(localized: "Your saved practice history is full. Remove an entry before adding another.")
        } catch {
            message = String(localized: "Your change could not be saved. Your previous progress is safe.")
        }
        return false
    }

    func addPersonalPractice(path: Path, title: String) async -> Bool {
        await apply { profile in
            let day = try DayPolicy(timezoneID: profile.timezoneID).ordinal(at: .now)
            try profile.addPersonalPractice(path: path, title: title, today: day)
        }
    }
    func completePersonalPractice(id: UUID) async {
        await apply { profile in
            let day = try DayPolicy(timezoneID: profile.timezoneID).ordinal(at: .now)
            try profile.completePersonalPractice(id: id, today: day)
        }
    }
    func removePersonalPractice(id: UUID) async {
        await apply { try $0.removePersonalPractice(id: id) }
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

    func select(_ path: Path) async {
        await apply { $0.selectedPath = path }
    }

    /// Daily time from You: which version each step suggests first.
    func setPreference(_ preference: StartingPreference) async {
        await apply { $0.preference = preference }
    }

    private func journeyAction(_ challenge: Challenge,
                               _ action: @escaping @Sendable (inout PathProgress, Int, Bool) throws -> Void) async {
        // Acquire the operation boundary BEFORE awaiting StoreKit. A second
        // tap, restore or path switch cannot overtake an in-flight action.
        guard !busy, let store, let curriculum, curriculum.contains(challenge) else { return }
        busy = true
        defer { busy = false }
        let grants = challenge.day > 7 ? await purchases.verifiedGrants() : []
        guard !Task.isCancelled else { return }
        _ = await commit({ profile in
            guard profile.selectedPath == challenge.path else { throw JourneyError.unavailable }
            let day = try DayPolicy(timezoneID: profile.timezoneID).ordinal(at: .now)
            let entitled = grants.contains { $0.allowsAccess(at: .now) }
            try profile.mutate(challenge.path) { progress in try action(&progress, day, entitled) }
        }, to: store)
    }

    func begin(_ challenge: Challenge, variant: Variant) async {
        await journeyAction(challenge) { progress, day, entitled in
            try progress.begin(challenge, variant: variant, today: day, entitled: entitled)
        }
    }

    func complete(_ challenge: Challenge) async {
        await journeyAction(challenge) { progress, day, entitled in
            _ = try progress.complete(challenge, today: day, entitled: entitled)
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
            launch = .ready(await store.snapshot())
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
            try await store.restoreBackup(data)
            launch = .ready(await store.snapshot())
            return true
        } catch {
            message = String(localized: "This backup could not be restored. Your previous progress is safe.")
            return false
        }
    }

    func rate(path: Path, id: Int, rating: DifficultyRating) async {
        await apply { profile in try profile.mutate(path) { try $0.rate(challengeID: id, rating: rating) } }
    }
}
