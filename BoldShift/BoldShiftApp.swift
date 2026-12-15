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
                    if scenePhase == .active {
                        await model.purchases.refresh()
                        await model.reconcilePracticeActivity()
                    }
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
    let livePractice = PracticeActivityManager()
    private(set) var launch: Launch = .loading
    private(set) var curriculum: Curriculum?
    private(set) var busy = false
    var message: String?
    @ObservationIgnored private var store: ProgressStore?
    private var savedPhotos: [StepPhoto] = []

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
        await livePractice.stop()
        store = nil
        savedPhotos = []
        photoCache.removeAllObjects()
        curriculum = nil
        do {
            guard let url = Bundle.main.url(forResource: "content", withExtension: "json") else {
                throw JourneyError.invalidState
            }
            let loaded = try Curriculum.load(Data(contentsOf: url))
            curriculum = loaded
            #if DEBUG
            if let seed = DebugSeed.requested { try DebugSeed.write(seed, to: storageURL(), curriculum: loaded) }
            #endif
            do {
                let opened = try ProgressStore(url: storageURL(), curriculum: loaded)
                let snapshot = await opened.snapshot()
                // A completed store open must publish its state even if the root
                // view disappears behind the privacy cover during the await.
                store = opened
                savedPhotos = await opened.photoSnapshot()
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
            savedPhotos = await opened.photoSnapshot()
            photoCache.removeAllObjects()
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
            await livePractice.stop()
            store = nil
            savedPhotos = []
            photoCache.removeAllObjects()
            reminders.disable()
            for key in ["hapticsEnabled", "soundsEnabled", "climb.closedCompletion", "climb.seenTips", "climb.firstSparkShown", "climb.arrivedStep", "backup.lastExport", "reminder.cue"] {
                UserDefaults.standard.removeObject(forKey: key)
            }
            privacy.resetAfterErase()
            launch = curriculum == nil ? .failed : .onboarding
            message = curriculum == nil
                ? "Local data was erased. Try opening BoldShift again."
                : nil
        } catch {
            message = String(localized: "Erasure did not finish. Some photos or recovery copies may have been deleted. Your active progress was not intentionally replaced. Try again.")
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
            savedPhotos = await opened.photoSnapshot()
            photoCache.removeAllObjects()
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

    /// The inverse of `day(for:)`: noon, local time, on that day number (days since 1 Jan 1970).
    func date(for profile: Profile, day: Int) -> Date? {
        var utc = Calendar(identifier: .gregorian)
        utc.timeZone = .gmt
        guard let zone = TimeZone(identifier: profile.timezoneID),
              let midnight = utc.date(byAdding: .day, value: day, to: Date(timeIntervalSince1970: 0)) else { return nil }
        let parts = utc.dateComponents([.year, .month, .day], from: midnight)
        var local = Calendar(identifier: .gregorian)
        local.timeZone = zone
        return local.date(from: DateComponents(year: parts.year, month: parts.month, day: parts.day, hour: 12))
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
            await reconcilePracticeActivity()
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
                               _ action: @escaping @Sendable (inout PathProgress, Int, Bool) throws -> Void) async -> Bool {
        // Acquire the operation boundary BEFORE awaiting StoreKit. A second
        // tap, restore or path switch cannot overtake an in-flight action.
        guard !busy, let store, let curriculum, curriculum.contains(challenge) else { return false }
        busy = true
        defer { busy = false }
        let grants = challenge.day > 7 ? await purchases.verifiedGrants() : []
        guard !Task.isCancelled else { return false }
        return await commit({ profile in
            guard profile.selectedPath == challenge.path else { throw JourneyError.unavailable }
            let day = try DayPolicy(timezoneID: profile.timezoneID).ordinal(at: .now)
            let entitled = grants.contains { $0.allowsAccess(at: .now) }
            try profile.mutate(challenge.path) { progress in try action(&progress, day, entitled) }
        }, to: store)
    }

    /// True once the step is saved; on failure `message` explains and progress is unchanged.
    @discardableResult
    func begin(_ challenge: Challenge, variant: Variant) async -> Bool {
        await journeyAction(challenge) { progress, day, entitled in
            try progress.begin(challenge, variant: variant, today: day, entitled: entitled)
        }
    }

    @discardableResult
    func complete(_ challenge: Challenge) async -> Bool {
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

    /// Restores a kept copy through the normal restore, so the current progress is kept too.
    func restoreRetainedCopy(id: UUID) async -> Bool {
        guard let store, !busy else { return false }
        busy = true
        defer { busy = false }
        guard let data = try? await store.retainedRecoveryData(id: id) else {
            message = String(localized: "This copy couldn't be read. Your progress is unchanged.")
            return false
        }
        return await restore(data, to: store)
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
        return await restore(data, to: store)
    }

    private func restore(_ data: Data, to store: ProgressStore) async -> Bool {
        do {
            try await store.restoreBackup(data)
            await livePractice.stop()
            savedPhotos = await store.photoSnapshot()
            photoCache.removeAllObjects()
            launch = .ready(await store.snapshot())
            return true
        } catch {
            message = String(localized: "This backup could not be restored. Your previous progress is safe.")
            return false
        }
    }

    // MARK: Read-only Live Activity
    func reconcilePracticeActivity() async {
        guard case .ready(let profile) = launch else {
            await livePractice.stop()
            return
        }
        let path = profile.selectedPath
        let progress = profile.progress(for: path)
        await livePractice.reconcile(path: path, attempt: progress.attempt, today: day(for: profile),
                                     entitled: progress.completedCount < 7 || purchases.hasPro)
    }

    func startPracticeActivity(_ challenge: Challenge, privacy: PrivacyLock) async {
        guard !busy, !privacy.enabled, !privacy.authenticating,
              case .ready(let profile) = launch, profile.selectedPath == challenge.path,
              curriculum?.contains(challenge) == true,
              let attempt = profile.progress(for: challenge.path).attempt,
              attempt.challengeID == challenge.id else { return }
        busy = true
        defer { busy = false }
        let grants = challenge.day > 7 ? await purchases.verifiedGrants() : []
        let now = Date.now
        guard !Task.isCancelled, !privacy.enabled, !privacy.authenticating,
              day(for: profile, date: now) == attempt.dayOrdinal,
              challenge.day <= 7 || grants.contains(where: { $0.allowsAccess(at: now) }) else {
            message = String(localized: "This step is no longer available for a Live Activity.")
            return
        }
        await livePractice.start(path: challenge.path, attempt: attempt, timezoneID: profile.timezoneID, now: now)
    }

    // MARK: Step completion and photos
    func finishStep(_ challenge: Challenge, rating: DifficultyRating?, note: String, jpeg: Data?) async -> Bool {
        guard !busy, let store, let curriculum, curriculum.contains(challenge),
              case .ready(let profile) = launch, profile.selectedPath == challenge.path else { return false }
        busy = true
        defer { busy = false }
        let grants = challenge.day > 7 ? await purchases.verifiedGrants() : []
        guard !Task.isCancelled else { return false }
        do {
            let now = Date.now
            let today = try DayPolicy(timezoneID: profile.timezoneID).ordinal(at: now)
            try await store.finishStep(challenge, today: today, entitled: grants.contains { $0.allowsAccess(at: now) },
                                       rating: rating, note: note, jpeg: jpeg)
            await livePractice.stop()
            savedPhotos = await store.photoSnapshot()
            photoCache.removeAllObjects()
            launch = .ready(await store.snapshot())
            return true
        } catch {
            message = String(localized: "The step and memory could not be saved. Try a shorter note or a smaller photo, or remove the photo and try again.")
            return false
        }
    }

    func setPhoto(path: Path, id: Int, day: Int, jpeg: Data?) async -> Bool {
        guard !busy, let store else { return false }
        busy = true
        defer { busy = false }
        do {
            try await store.setPhoto(path: path, challengeID: id, dayOrdinal: day, jpeg: jpeg)
            savedPhotos = await store.photoSnapshot()
            photoCache.removeObject(forKey: "\(path.rawValue)-\(id)" as NSString)
            return true
        } catch {
            message = String(localized: "The photo could not be saved or removed. Your previous memory is unchanged.")
            return false
        }
    }

    private let photoCache: NSCache<NSString, UIImage> = {
        let cache = NSCache<NSString, UIImage>()
        cache.countLimit = 12
        cache.totalCostLimit = 48 * 1024 * 1024
        return cache
    }()

    func photo(path: Path, id: Int) -> UIImage? {
        guard let record = savedPhotos.first(where: { $0.path == path && $0.challengeID == id }) else { return nil }
        let key = "\(path.rawValue)-\(id)" as NSString
        if let cached = photoCache.object(forKey: key) { return cached }
        guard let image = UIImage(data: record.jpeg)?.preparingForDisplay() else { return nil }
        let cost = image.cgImage.map { $0.bytesPerRow * $0.height } ?? 0
        photoCache.setObject(image, forKey: key, cost: cost)
        return image
    }

    func photoSteps(path: Path, in completions: [Completion]) -> [Completion] {
        completions.reversed().filter { completion in
            savedPhotos.contains { $0.path == path && $0.challengeID == completion.challengeID && $0.dayOrdinal == completion.dayOrdinal }
        }
    }

    func rate(path: Path, id: Int, rating: DifficultyRating) async {
        await apply { profile in try profile.mutate(path) { try $0.rate(challengeID: id, rating: rating) } }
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
    /// Three steps done, the last one yesterday: an ordinary day.
    case ready
    /// Seven steps done without Pro: the Camp 1 free limit (mockup 34).
    case campLimit
    /// Six steps done and a note on step 2: the next step reaches Camp 1 and echoes the note.
    case campEve
    /// Four steps done, the last ten days ago: welcome back (mockup 35).
    case welcomeBack
    /// All sixty steps done: the summit (mockup 36).
    case summit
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
        for key in ["climb.closedCompletion", "climb.arrivedStep"] { UserDefaults.standard.removeObject(forKey: key) }
        let files = FileManager.default
        try? files.removeItem(at: url.deletingLastPathComponent())
        try files.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        if seed == .fresh { return }
        if seed == .recovery {
            try Data("not a BoldShift file".utf8).write(to: url)
            return
        }
        let (steps, lastDaysAgo): (Int, Int) = switch seed {
        case .fresh, .recovery, .ready: (3, 1)
        case .campLimit: (7, 1)
        case .campEve: (6, 1)
        case .welcomeBack: (4, 10)
        case .summit: (60, 1)
        }
        let timezone = TimeZone.current.identifier
        let today = try DayPolicy(timezoneID: timezone).ordinal(at: .now)
        var profile = try Profile(timezoneID: timezone, selectedPath: .social, preference: .standard)
        try profile.mutate(.social) { progress in
            for day in 1...steps {
                guard let challenge = curriculum.challenge(path: .social, day: day) else { throw JourneyError.invalidState }
                // One step a day, ending `lastDaysAgo` days before today.
                let on = today - lastDaysAgo - (steps - day)
                try progress.begin(challenge, variant: .standard, today: on, entitled: true)
                _ = try progress.complete(challenge, today: on, entitled: true)
                // The summit has a rated history, so Growth has something to observe.
                if seed == .summit { try? progress.rate(challengeID: challenge.id, rating: .right) }
                if seed == .campEve && day == 2 {
                    try? progress.reflect(challengeID: challenge.id, note: "My voice shook, but I said hello first.", mood: nil)
                }
            }
        }
        _ = try ProgressStore(url: url, initial: profile, curriculum: curriculum)
    }
}
#endif
