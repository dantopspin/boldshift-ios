import Foundation
import CryptoKit
import Testing
@testable import BoldShiftCore

/// Progress is kept twice, so one damaged or missing file never costs anyone their climb.
private struct Saved {
    let folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    var url: URL { folder.appendingPathComponent("progress.json") }
    var copy: URL { ProgressStore.secondCopyURL(for: url) }
    func open() throws -> ProgressStore { try ProgressStore(url: url) }
    func start() throws -> ProgressStore {
        try ProgressStore(url: url, initial: Profile(timezoneID: "Asia/Aqtobe", selectedPath: .social, preference: .standard))
    }
    func damagedFiles() throws -> [Data] {
        try FileManager.default.contentsOfDirectory(at: folder, includingPropertiesForKeys: nil)
            .filter { $0.lastPathComponent.hasPrefix("progress-damaged-") }.map { try Data(contentsOf: $0) }
    }
    func clean() { try? FileManager.default.removeItem(at: folder) }
}

@Test func everySaveKeepsAnIdenticalSecondCopy() async throws {
    let saved = Saved(); defer { saved.clean() }
    let store = try saved.start()
    #expect(try Data(contentsOf: saved.copy) == Data(contentsOf: saved.url))
    try await store.transaction { $0.selectedPath = .speaking }
    #expect(try Data(contentsOf: saved.copy) == Data(contentsOf: saved.url))
}

@Test func aDamagedFileOpensTheSecondCopyWithTheLatestChange() async throws {
    let saved = Saved(); defer { saved.clean() }
    try await saved.start().transaction { $0.selectedPath = .speaking }
    let whole = try Data(contentsOf: saved.url)
    // Cut short, emptied, or replaced by something else.
    for broken in [whole.prefix(whole.count / 2), Data(), Data("not json".utf8)] {
        try Data(broken).write(to: saved.url)
        let store = try saved.open()
        #expect(await store.openedSecondCopy)
        #expect(await store.snapshot().selectedPath == .speaking)
        #expect(try saved.damagedFiles().contains(Data(broken)))
        #expect(try Data(contentsOf: saved.url) == Data(contentsOf: saved.copy))
        #expect(await !(try saved.open()).openedSecondCopy)
    }
}

@Test func aMissingFileIsNeverTakenForAFirstLaunch() async throws {
    let saved = Saved(); defer { saved.clean() }
    try await saved.start().transaction { $0.selectedPath = .assertiveness }
    try FileManager.default.removeItem(at: saved.url)
    // Even when the app offers a new profile, the kept one wins.
    let store = try saved.start()
    #expect(await store.snapshot().selectedPath == .assertiveness)
    #expect(FileManager.default.fileExists(atPath: saved.url.path))
}

@Test func progressSavedBeforeSecondCopiesGetsOneWhenOpened() async throws {
    let saved = Saved(); defer { saved.clean() }
    _ = try saved.start()
    try FileManager.default.removeItem(at: saved.copy)
    _ = try saved.open()
    #expect(try Data(contentsOf: saved.copy) == Data(contentsOf: saved.url))
}

@Test func aNewerAppsFileIsNeverReplacedByTheSecondCopy() throws {
    let saved = Saved(); defer { saved.clean() }
    _ = try saved.start()
    let newer = Data(#"{"version":999,"profile":{}}"#.utf8)
    try newer.write(to: saved.url)
    #expect(throws: JourneyError.unsupportedVersion) { try saved.open() }
    #expect(try Data(contentsOf: saved.url) == newer)
}

@Test func aSecondCopyThatCannotBeWrittenNeverBlocksASave() async throws {
    let saved = Saved(); defer { saved.clean() }
    let store = try saved.start()
    try FileManager.default.removeItem(at: saved.copy)
    try FileManager.default.createDirectory(at: saved.copy.appendingPathComponent("blocked"), withIntermediateDirectories: true)
    try await store.transaction { $0.selectedPath = .speaking }
    #expect(await (try saved.open()).snapshot().selectedPath == .speaking)
}

@Test func erasingRemovesBothCopies() async throws {
    let saved = Saved(); defer { saved.clean() }
    try await saved.start().eraseLocalData()
    #expect(!FileManager.default.fileExists(atPath: saved.url.path))
    #expect(!FileManager.default.fileExists(atPath: saved.copy.path))
    #expect(throws: CocoaError.self) { try saved.open() }
}

/// Earlier versions left the folder out of iPhone backups. Opening the app puts it back in.
@Test func progressAndPhotosAreIncludedInDeviceBackups() async throws {
    let saved = Saved(); defer { saved.clean() }
    _ = try saved.start()
    let photos = saved.folder.appendingPathComponent("photos", isDirectory: true)
    try FileManager.default.createDirectory(at: photos, withIntermediateDirectories: true)
    // The mark on disk itself. The system's own answer about it is cached, and can lag behind a change.
    func isLeftOut(_ url: URL) -> Bool { getxattr(url.path, "com.apple.metadata:com_apple_backup_excludeItem", nil, 0, 0, 0) > 0 }
    func settles(_ url: URL, leftOut: Bool) async throws -> Bool {
        for _ in 0..<100 where isLeftOut(url) != leftOut { try await Task.sleep(for: .milliseconds(20)) }
        return isLeftOut(url) == leftOut
    }
    for folder in [saved.folder, photos] {
        var folder = URL(fileURLWithPath: folder.path), values = URLResourceValues()
        values.isExcludedFromBackup = true
        try folder.setResourceValues(values)
        #expect(try await settles(folder, leftOut: true))
    }
    _ = try saved.open()
    for folder in [saved.folder, photos] { #expect(try await settles(folder, leftOut: false)) }
}

/// Progress saved by the version before this one, damaged before it was ever upgraded.
@Test func aSecondCopyFromThePreviousFormatStillOpens() async throws {
    let saved = Saved(); defer { saved.clean() }
    try await saved.start().transaction { $0.selectedPath = .speaking }
    var file = try #require(JSONSerialization.jsonObject(with: Data(contentsOf: saved.copy)) as? [String: Any])
    #expect(file["version"] as? Int == 6)
    file["version"] = 3
    try JSONSerialization.data(withJSONObject: file).write(to: saved.copy)
    try Data("not json".utf8).write(to: saved.url)
    let store = try saved.open()
    #expect(await store.openedSecondCopy)
    #expect(await store.snapshot().selectedPath == .speaking)
}

/// Simulates an interrupted copy refresh while the new primary was already committed.
@Test func aFencedStaleCopyNeverOpensOrStartsOver() async throws {
    let saved = Saved(); defer { saved.clean() }
    let store = try saved.start()
    try await store.setPerson(name: "Old name", goal: "", portrait: .keep)
    let stale = try Data(contentsOf: saved.copy)
    try await store.setPerson(name: "", goal: "", portrait: .remove)
    let current = try Data(contentsOf: saved.url)
    try stale.write(to: saved.copy)
    let pending = ProgressStore.pendingCopyURL(for: saved.url)
    try Data(SHA256.hash(data: current)).write(to: pending)
    // A valid primary repairs the stale copy.
    let reopened = try saved.open()
    #expect(await reopened.snapshot().person.isEmpty)
    #expect(try Data(contentsOf: saved.copy) == current)
    #expect(!FileManager.default.fileExists(atPath: pending.path))
    // The same interrupted state, with the primary missing or damaged, must fail closed.
    try stale.write(to: saved.copy)
    try Data(SHA256.hash(data: current)).write(to: pending)
    try FileManager.default.removeItem(at: saved.url)
    #expect(throws: JourneyError.invalidState) { try saved.start() }
    #expect(!FileManager.default.fileExists(atPath: saved.url.path))
    try Data("damaged".utf8).write(to: saved.url)
    #expect(throws: (any Error).self) { try saved.open() }
    #expect(try Data(contentsOf: saved.copy) == stale)
}

@Test func matchingFenceAllowsRecoveryAfterCopyWasCommitted() async throws {
    let saved = Saved(); defer { saved.clean() }
    let store = try saved.start()
    try await store.setPerson(name: "Sam", goal: "", portrait: .keep)
    let bytes = try Data(contentsOf: saved.copy)
    let pending = ProgressStore.pendingCopyURL(for: saved.url)
    try Data(SHA256.hash(data: bytes)).write(to: pending)
    try FileManager.default.removeItem(at: saved.url)
    let recovered = try saved.open()
    #expect(await recovered.openedSecondCopy)
    #expect(await recovered.snapshot().person.name == "Sam")
    #expect(!FileManager.default.fileExists(atPath: pending.path))
}

@Test func eraseAlsoClearsAnInterruptedCopyFence() async throws {
    let saved = Saved(); defer { saved.clean() }
    let store = try saved.start()
    let pending = ProgressStore.pendingCopyURL(for: saved.url)
    try Data(repeating: 1, count: 32).write(to: pending)
    try await store.eraseLocalData()
    #expect(!FileManager.default.fileExists(atPath: pending.path))
    #expect(throws: CocoaError.self) { try saved.open() }
}

@Test func aLegacySecondCopyWithAMissingPortraitCanExportAgain() async throws {
    struct V3: Encodable { let version = 3; let profile: Profile }
    let saved = Saved(); defer { saved.clean() }
    let store = try saved.start()
    var old = await store.snapshot()
    try old.setPerson(Person(name: "Sam", goal: "Speak up", photoID: UUID()))
    try JSONEncoder().encode(V3(profile: old)).write(to: saved.copy)
    try Data("damaged".utf8).write(to: saved.url)
    let recovered = try saved.open()
    #expect(await recovered.recoveredMissingPortrait)
    #expect(await recovered.snapshot().person == Person(name: "Sam", goal: "Speak up"))
    let backup = try await recovered.exportBackup()
    #expect(try ProgressStore.validateBackup(backup).person == Person(name: "Sam", goal: "Speak up"))
}

@Test func explicitlyChosenBackupCanRecoverAMissingPrimaryWithAStaleFence() async throws {
    let saved = Saved(); defer { saved.clean() }
    let root = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
    let c = try Curriculum.load(Data(contentsOf: root.appendingPathComponent("Content/content.json")))
    let store = try saved.start()
    let stale = try Data(contentsOf: saved.copy)
    try await store.setPerson(name: "Sam", goal: "", portrait: .keep)
    let backup = try await store.exportBackup()
    let current = try Data(contentsOf: saved.url)
    try stale.write(to: saved.copy)
    try Data(SHA256.hash(data: current)).write(to: ProgressStore.pendingCopyURL(for: saved.url))
    try FileManager.default.removeItem(at: saved.url)
    #expect(throws: JourneyError.invalidState) { try saved.open() }
    _ = try ProgressStore.recoverDamagedPrimary(at: saved.url, from: backup, curriculum: c)
    let recovered = try saved.open()
    #expect(await recovered.snapshot().person.name == "Sam")
    #expect(!FileManager.default.fileExists(atPath: ProgressStore.pendingCopyURL(for: saved.url).path))
}
