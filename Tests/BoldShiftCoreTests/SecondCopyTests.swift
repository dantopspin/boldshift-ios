import Foundation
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
    func isLeftOut(_ url: URL) throws -> Bool {
        // A new URL each time: resource values are cached on the old one.
        try URL(fileURLWithPath: url.path).resourceValues(forKeys: [.isExcludedFromBackupKey]).isExcludedFromBackup == true
    }
    for folder in [saved.folder, photos] {
        var folder = URL(fileURLWithPath: folder.path), values = URLResourceValues()
        values.isExcludedFromBackup = true
        try folder.setResourceValues(values)
        #expect(try isLeftOut(folder))
    }
    _ = try saved.open()
    #expect(try !isLeftOut(saved.folder))
    #expect(try !isLeftOut(photos))
}

/// Progress saved by the version before this one, damaged before it was ever upgraded.
@Test func aSecondCopyFromThePreviousFormatStillOpens() async throws {
    let saved = Saved(); defer { saved.clean() }
    try await saved.start().transaction { $0.selectedPath = .speaking }
    var file = try #require(JSONSerialization.jsonObject(with: Data(contentsOf: saved.copy)) as? [String: Any])
    #expect(file["version"] as? Int == 3)
    file["version"] = 2
    try JSONSerialization.data(withJSONObject: file).write(to: saved.copy)
    try Data("not json".utf8).write(to: saved.url)
    let store = try saved.open()
    #expect(await store.openedSecondCopy)
    #expect(await store.snapshot().selectedPath == .speaking)
}
