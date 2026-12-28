import Foundation

public struct RetainedRecoveryFile: Identifiable, Equatable, Sendable {
    public let id: UUID
    public let byteCount: Int
    public let modifiedAt: Date?
}

/// Single app-process writer. Do not use from a widget or extension until cross-process coordination exists.
public actor ProgressStore {
    public static let maximumBackupBytes = 64 * 1024 * 1024
    public static let maximumNewPhotoBytes = 192 * 1024
    private static let maximumLegacyPhotoBytes = 8 * 1024 * 1024
    private static let maximumProfileBytes = 8 * 1024 * 1024
    private enum RecoveryError: Error { case healthyPrimary }
    private struct Header: Decodable { let version: Int }
    private struct Envelope: Codable {
        let version: Int
        let profile: Profile
        var photos: [String: Data]? = nil
    }
    private let url: URL
    private let curriculum: Curriculum?
    private var profile: Profile
    private var erased = false
    public private(set) var legacyPhotoIssues = 0

    public init(url: URL, initial: Profile? = nil, curriculum: Curriculum? = nil) throws {
        self.url = url
        self.curriculum = curriculum
        let data: Data
        do {
            data = try Self.boundedRead(at: url, limit: Self.maximumProfileBytes)
        } catch let error as CocoaError where error.code == .fileReadNoSuchFile {
            guard let initial else { throw error }
            try initial.validate()
            try curriculum?.validateHistory(initial)
            guard initial.photoIDs.isEmpty else { throw JourneyError.invalidState }
            profile = initial
            try Self.save(initial, to: url)
            return
        }
        // No missing file after this point is treated as a first launch.
        do {
            try Self.prepareDirectory(for: url)
            let envelope = try Self.decode(data, curriculum: curriculum, external: false)
            var loaded = envelope.profile
            if envelope.version == 1 {
                let migrated = try Self.migrateLegacyPhotos(loaded, at: url)
                loaded = migrated.profile
                legacyPhotoIssues = migrated.skipped
                try Self.save(loaded, to: url)
            }
            profile = loaded
        } catch let error as CocoaError where error.code == .fileReadNoSuchFile {
            throw JourneyError.invalidState
        }
    }
    public func snapshot() -> Profile { profile }

    /// Commit to disk first. If persistence fails, the in-memory state is unchanged.
    public func transaction(_ change: @Sendable (inout Profile) throws -> Void) throws {
        guard !erased else { throw JourneyError.unavailable }
        var candidate = profile
        try change(&candidate)
        try candidate.validate()
        try candidate.validateTransition(from: profile)
        try curriculum?.validateHistory(candidate)
        guard Set(candidate.photoIDs).isSubset(of: Set(profile.photoIDs)) else { throw JourneyError.invalidState }
        try Self.save(candidate, to: url)
        profile = candidate
    }

    /// Stage immutable JPEG bytes before publishing a single completion transaction.
    /// A failed profile write removes the staged file best-effort; it is never displayed.
    public func transactionWithPhoto(_ photo: Data?, change: @Sendable (inout Profile, UUID?) throws -> Void) throws {
        guard !erased else { throw JourneyError.unavailable }
        let id = photo.map { _ in UUID() }
        if let photo {
            guard Self.validJPEG(photo, limit: Self.maximumNewPhotoBytes) else { throw JourneyError.invalidState }
        }
        var candidate = profile
        try change(&candidate, id)
        try candidate.validate()
        try candidate.validateTransition(from: profile)
        try curriculum?.validateHistory(candidate)
        let additions = Set(candidate.photoIDs).subtracting(profile.photoIDs)
        guard additions == Set(id.map { [$0] } ?? [UUID]()) else { throw JourneyError.invalidState }
        if let id, let photo { try Self.installPhoto(photo, id: id, beside: url) }
        do {
            try Self.save(candidate, to: url)
            profile = candidate
        } catch {
            if let id { try? FileManager.default.removeItem(at: Self.photoURL(id: id, beside: url)) }
            throw error
        }
    }

    /// Export the authoritative snapshot and all its referenced memory photos.
    /// Exported files contain private, unencrypted data.
    public func exportBackup() throws -> Data {
        guard !erased else { throw JourneyError.unavailable }
        return try Self.export(profile, at: url, curriculum: curriculum)
    }

    private static func export(_ profile: Profile, at url: URL, curriculum: Curriculum?) throws -> Data {
        try profile.validate()
        try curriculum?.validateHistory(profile)
        var photos: [String: Data] = [:]
        var total = 0
        for id in profile.photoIDs {
            let data = try boundedRead(at: photoURL(id: id, beside: url), limit: maximumLegacyPhotoBytes)
            guard validJPEG(data, limit: maximumLegacyPhotoBytes) else { throw JourneyError.invalidState }
            total += data.count
            guard total <= maximumBackupBytes * 3 / 4 - maximumProfileBytes else { throw JourneyError.invalidState }
            photos[id.uuidString] = data
        }
        let data = try JSONEncoder().encode(Envelope(version: 2, profile: profile, photos: photos))
        guard data.count <= maximumBackupBytes else { throw JourneyError.invalidState }
        return data
    }

    private static func validJPEG(_ data: Data, limit: Int) -> Bool {
        (4...limit).contains(data.count) && data.starts(with: [0xff, 0xd8]) && data.suffix(2).elementsEqual([0xff, 0xd9])
    }

    public static func photoURL(id: UUID, beside primary: URL) -> URL {
        primary.deletingLastPathComponent().appendingPathComponent("photos", isDirectory: true).appendingPathComponent(id.uuidString + ".jpg")
    }

    private static func installPhoto(_ data: Data, id: UUID, beside primary: URL) throws {
        let target = photoURL(id: id, beside: primary)
        try prepareDirectory(for: target)
        if FileManager.default.fileExists(atPath: target.path) {
            // A restored UUID must never overwrite a different memory.
            guard try boundedRead(at: target, limit: maximumLegacyPhotoBytes) == data else { throw JourneyError.invalidState }
            return
        }
        try writeProtected(data, to: target)
    }

    private static func migrateLegacyPhotos(_ original: Profile, at url: URL) throws -> (profile: Profile, skipped: Int) {
        var candidate = original
        var skipped = 0
        for path in Path.allCases {
            for completion in original.progress(for: path).completions where completion.photoID == nil {
                let source = url.deletingLastPathComponent().appendingPathComponent("photos", isDirectory: true)
                    .appendingPathComponent("\(path.rawValue)-\(completion.challengeID).jpg")
                guard FileManager.default.fileExists(atPath: source.path) else { continue }
                guard let data = try? boundedRead(at: source, limit: maximumLegacyPhotoBytes),
                      validJPEG(data, limit: maximumLegacyPhotoBytes) else {
                    // Preserve the original on disk; a damaged memory cannot block
                    // otherwise valid progress or be attached to an unrelated step.
                    skipped += 1
                    continue
                }
                let id = UUID()
                try installPhoto(data, id: id, beside: url)
                try candidate.mutate(path) { try $0.attachPhoto(challengeID: completion.challengeID, photoID: id) }
            }
        }
        return (candidate, skipped)
    }

    /// FileHandle and Data(contentsOf:) report ENOENT with different Cocoa
    /// codes. Normalize at open only; permission and read errors stay distinct.
    private static func openForReading(at url: URL) throws -> FileHandle {
        do {
            return try FileHandle(forReadingFrom: url)
        } catch let error as CocoaError where error.code == .fileNoSuchFile || error.code == .fileReadNoSuchFile {
            throw CocoaError(.fileReadNoSuchFile, userInfo: [NSURLErrorKey: url])
        }
    }

    /// A bounded read, even if the source changes after metadata inspection.
    public static func readBackup(at url: URL) throws -> Data {
        try boundedRead(at: url, limit: maximumBackupBytes)
    }

    private static func boundedRead(at url: URL, limit: Int) throws -> Data {
        let handle = try openForReading(at: url)
        defer { try? handle.close() }
        var result = Data()
        while result.count <= limit {
            let remaining = limit + 1 - result.count
            guard let chunk = try handle.read(upToCount: min(remaining, 64 * 1024)), !chunk.isEmpty else { break }
            result.append(chunk)
        }
        guard result.count <= limit else { throw JourneyError.invalidState }
        return result
    }

    /// First-launch restore must not overwrite an existing primary file.
    /// Called only before opening the single app-process store.
    public static func installBackup(at url: URL, from data: Data, curriculum: Curriculum) throws {
        let envelope = try decode(data, curriculum: curriculum, external: true)
        do {
            try openForReading(at: url).close()
            throw JourneyError.invalidState
        } catch let error as CocoaError where error.code == .fileReadNoSuchFile {
            try installPhotos(envelope, at: url)
            try save(envelope.profile, to: url)
        }
    }

    public static func validateBackup(_ data: Data, curriculum: Curriculum? = nil) throws -> Profile {
        try decode(data, curriculum: curriculum, external: true).profile
    }

    private static func decode(_ data: Data, curriculum: Curriculum?, external: Bool) throws -> Envelope {
        guard data.count <= maximumBackupBytes else { throw JourneyError.invalidState }
        let decoder = JSONDecoder()
        let header = try decoder.decode(Header.self, from: data)
        guard header.version == 1 || header.version == 2 else { throw JourneyError.unsupportedVersion }
        let envelope = try decoder.decode(Envelope.self, from: data)
        try envelope.profile.validate()
        try curriculum?.validateHistory(envelope.profile)
        if external {
            let images = envelope.photos ?? [:]
            guard Set(images.keys) == Set(envelope.profile.photoIDs.map(\.uuidString)),
                  images.values.allSatisfy({ validJPEG($0, limit: maximumLegacyPhotoBytes) }) else { throw JourneyError.invalidState }
        } else if envelope.photos != nil {
            throw JourneyError.invalidState
        }
        return envelope
    }

    private static func installPhotos(_ envelope: Envelope, at url: URL) throws {
        for id in envelope.profile.photoIDs {
            guard let data = envelope.photos?[id.uuidString] else { throw JourneyError.invalidState }
            try installPhoto(data, id: id, beside: url)
        }
    }

    /// Only after explicit user confirmation. Keep the previous snapshot on disk
    /// until the replacement has been validated and persisted.
    /// Replaces progress with a valid backup. The current progress is kept first as a retained
    /// copy (listed in Recovery copies), so restoring the wrong file can be undone.
    public func restoreBackup(_ data: Data) throws {
        guard !erased else { throw JourneyError.unavailable }
        let envelope = try Self.decode(data, curriculum: curriculum, external: true)
        let current = try Self.export(profile, at: url, curriculum: curriculum)
        try Self.prepareDirectory(for: url)
        try Self.writeProtected(current, to: url.deletingLastPathComponent().appendingPathComponent(Self.retainedName(UUID())))
        try Self.installPhotos(envelope, at: url)
        try Self.save(envelope.profile, to: url)
        profile = envelope.profile
    }

    /// Recovery for an unreadable *existing* primary file. The original is
    /// retained in a protected sibling file before any replacement. Never use
    /// this for permission failures, missing files, or a healthy profile.
    public static func recoverDamagedPrimary(at url: URL, from backup: Data, curriculum: Curriculum) throws -> URL {
        let envelope = try decode(backup, curriculum: curriculum, external: true)
        let original = try boundedRead(at: url, limit: maximumProfileBytes)
        do {
            _ = try decode(original, curriculum: curriculum, external: false)
            throw RecoveryError.healthyPrimary
        } catch JourneyError.unsupportedVersion {
            // A newer schema is not damage. Never downgrade it through recovery.
            throw JourneyError.unsupportedVersion
        } catch RecoveryError.healthyPrimary {
            throw JourneyError.invalidState
        } catch {
            // The bytes were readable but their structure or content is invalid.
        }
        let retained = url.deletingLastPathComponent()
            .appendingPathComponent(Self.retainedName(UUID()))
        try prepareDirectory(for: url)
        try writeProtected(original, to: retained)
        try installPhotos(envelope, at: url)
        try save(envelope.profile, to: url)
        return retained
    }

    public func retainedRecoveryFiles() throws -> [RetainedRecoveryFile] {
        guard !erased else { throw JourneyError.unavailable }
        let keys: Set<URLResourceKey> = [.isRegularFileKey, .isSymbolicLinkKey, .fileSizeKey, .contentModificationDateKey]
        let files = try FileManager.default.contentsOfDirectory(at: url.deletingLastPathComponent(),
                                                                includingPropertiesForKeys: Array(keys))
        return try files.compactMap { file -> RetainedRecoveryFile? in
            let name = file.lastPathComponent
            guard name.hasPrefix("progress-damaged-"), name.hasSuffix(".json"),
                  let id = UUID(uuidString: String(name.dropFirst("progress-damaged-".count).dropLast(5))),
                  name == Self.retainedName(id) else { return nil }
            let values = try file.resourceValues(forKeys: keys)
            guard values.isRegularFile == true, values.isSymbolicLink != true else { return nil }
            return RetainedRecoveryFile(id: id, byteCount: values.fileSize ?? 0, modifiedAt: values.contentModificationDate)
        }.sorted { ($0.modifiedAt ?? .distantPast) > ($1.modifiedAt ?? .distantPast) }
    }

    /// The bytes of one retained copy, so it can be restored (through `restoreBackup`, which
    /// validates it and keeps the current progress as a copy first).
    public func retainedRecoveryData(id: UUID) throws -> Data {
        guard try retainedRecoveryFiles().contains(where: { $0.id == id }) else { throw JourneyError.unavailable }
        return try Self.readBackup(at: url.deletingLastPathComponent().appendingPathComponent(Self.retainedName(id)))
    }

    public func removeRetainedRecoveryFile(id: UUID) throws {
        guard try retainedRecoveryFiles().contains(where: { $0.id == id }) else { throw JourneyError.unavailable }
        let file = url.deletingLastPathComponent().appendingPathComponent(Self.retainedName(id))
        try FileManager.default.removeItem(at: file)
    }

    /// Explicit destructive operation; ordinary mutations may never do this.
    /// Delete recovery copies first and primary last so an error cannot leave
    /// a surviving actor able to recreate a successfully deleted primary.
    public func eraseLocalData() throws {
        guard !erased else { return }
        try Self.eraseOwnedFiles(at: url)
        erased = true
    }

    /// Also usable when the primary cannot be decoded. Only the exact primary
    /// and app-generated recovery filenames are removed, never the directory.
    public static func eraseOwnedFiles(at url: URL) throws {
        let directory = url.deletingLastPathComponent()
        let entries: [URL]
        do {
            entries = try FileManager.default.contentsOfDirectory(at: directory, includingPropertiesForKeys: nil)
        } catch let error as CocoaError where error.code == .fileNoSuchFile || error.code == .fileReadNoSuchFile {
            return
        }
        for file in entries {
            let name = file.lastPathComponent
            guard name.hasPrefix("progress-damaged-"), name.hasSuffix(".json"),
                  let id = UUID(uuidString: String(name.dropFirst("progress-damaged-".count).dropLast(5))),
                  name == retainedName(id) else { continue }
            let values = try file.resourceValues(forKeys: [.isRegularFileKey, .isSymbolicLinkKey])
            guard values.isRegularFile == true, values.isSymbolicLink != true else {
                throw JourneyError.invalidState
            }
            try FileManager.default.removeItem(at: file)
        }
        if let photos = entries.first(where: { $0.lastPathComponent == "photos" }) {
            let values = try photos.resourceValues(forKeys: [.isDirectoryKey, .isSymbolicLinkKey])
            guard values.isDirectory == true, values.isSymbolicLink != true else { throw JourneyError.invalidState }
            try FileManager.default.removeItem(at: photos)
        }
        if let primary = entries.first(where: { $0.lastPathComponent == url.lastPathComponent }) {
            let values = try primary.resourceValues(forKeys: [.isRegularFileKey, .isSymbolicLinkKey])
            guard values.isRegularFile == true, values.isSymbolicLink != true else {
                throw JourneyError.invalidState
            }
            try FileManager.default.removeItem(at: primary)
        }
    }

    private static func retainedName(_ id: UUID) -> String {
        "progress-damaged-\(id.uuidString).json"
    }

    private static func save(_ profile: Profile, to url: URL) throws {
        let data = try JSONEncoder().encode(Envelope(version: 2, profile: profile))
        guard data.count <= maximumProfileBytes else { throw JourneyError.invalidState }
        try prepareDirectory(for: url)
        try writeProtected(data, to: url)
    }

    private static func prepareDirectory(for url: URL) throws {
        let directoryURL = url.deletingLastPathComponent()
        try FileManager.default.createDirectory(at: directoryURL, withIntermediateDirectories: true)
        #if os(iOS)
        var directory = directoryURL
        // The product promises local-only storage; explicit exported backups
        // remain the user's choice. Apply only to the app-owned data directory.
        var values = URLResourceValues()
        values.isExcludedFromBackup = true
        try directory.setResourceValues(values)
        #endif
    }

    private static func writeProtected(_ data: Data, to url: URL) throws {
        #if os(iOS)
        try data.write(to: url, options: [.atomic, .completeFileProtection])
        #else
        try data.write(to: url, options: [.atomic])
        #endif
    }
}
