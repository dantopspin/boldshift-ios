import Foundation

public struct RetainedRecoveryFile: Identifiable, Equatable, Sendable {
    public let id: UUID
    public let byteCount: Int
    public let modifiedAt: Date?
}

/// Single app-process writer. Do not use from a widget or extension until cross-process coordination exists.
public actor ProgressStore {
    public static let maximumBackupBytes = 8 * 1024 * 1024
    private enum RecoveryError: Error { case healthyPrimary }
    private struct Header: Decodable { let version: Int }
    private struct Envelope: Codable { let version: Int; let profile: Profile }
    private let url: URL
    private let curriculum: Curriculum?
    private var profile: Profile
    private var erased = false

    public init(url: URL, initial: Profile? = nil, curriculum: Curriculum? = nil) throws {
        self.url = url
        self.curriculum = curriculum
        do {
            let data = try Self.readBackup(at: url)
            try Self.prepareDirectory(for: url)
            profile = try Self.validateBackup(data, curriculum: curriculum)
        } catch let error as CocoaError where error.code == .fileReadNoSuchFile {
            guard let initial else { throw error }
            try initial.validate()
            try curriculum?.validateHistory(initial)
            profile = initial
            try Self.save(initial, to: url)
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
        try Self.save(candidate, to: url)
        profile = candidate
    }

    /// Export the authoritative, validated snapshot. The caller must warn users that
    /// exported files contain personal reflections and are not encrypted.
    public func exportBackup() throws -> Data {
        guard !erased else { throw JourneyError.unavailable }
        try profile.validate()
        try curriculum?.validateHistory(profile)
        let data = try JSONEncoder().encode(Envelope(version: 1, profile: profile))
        guard data.count <= Self.maximumBackupBytes else { throw JourneyError.invalidState }
        return data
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
        let handle = try openForReading(at: url)
        defer { try? handle.close() }
        var result = Data()
        while result.count <= maximumBackupBytes {
            let remaining = maximumBackupBytes + 1 - result.count
            guard let chunk = try handle.read(upToCount: min(remaining, 64 * 1024)), !chunk.isEmpty else { break }
            result.append(chunk)
        }
        guard result.count <= maximumBackupBytes else { throw JourneyError.invalidState }
        return result
    }

    /// First-launch restore must not overwrite an existing primary file.
    /// Called only before opening the single app-process store.
    public static func installBackup(at url: URL, from data: Data, curriculum: Curriculum) throws {
        let candidate = try validateBackup(data, curriculum: curriculum)
        do {
            try openForReading(at: url).close()
            throw JourneyError.invalidState
        } catch let error as CocoaError where error.code == .fileReadNoSuchFile {
            try save(candidate, to: url)
        }
    }

    public static func validateBackup(_ data: Data, curriculum: Curriculum? = nil) throws -> Profile {
        guard data.count <= maximumBackupBytes else { throw JourneyError.invalidState }
        let decoder = JSONDecoder()
        let header = try decoder.decode(Header.self, from: data)
        guard header.version == 1 else { throw JourneyError.unsupportedVersion }
        let envelope = try decoder.decode(Envelope.self, from: data)
        try envelope.profile.validate()
        try curriculum?.validateHistory(envelope.profile)
        return envelope.profile
    }

    /// Only after explicit user confirmation. Keep the previous snapshot on disk
    /// until the replacement has been validated and persisted.
    /// Replaces progress with a valid backup. The current progress is kept first as a retained
    /// copy (listed in Recovery copies), so restoring the wrong file can be undone.
    public func restoreBackup(_ data: Data) throws {
        guard !erased else { throw JourneyError.unavailable }
        let candidate = try Self.validateBackup(data, curriculum: curriculum)
        let current = try JSONEncoder().encode(Envelope(version: 1, profile: profile))
        try Self.prepareDirectory(for: url)
        try Self.writeProtected(current, to: url.deletingLastPathComponent().appendingPathComponent(Self.retainedName(UUID())))
        try Self.save(candidate, to: url)
        profile = candidate
    }

    /// Recovery for an unreadable *existing* primary file. The original is
    /// retained in a protected sibling file before any replacement. Never use
    /// this for permission failures, missing files, or a healthy profile.
    public static func recoverDamagedPrimary(at url: URL, from backup: Data, curriculum: Curriculum) throws -> URL {
        let candidate = try validateBackup(backup, curriculum: curriculum)
        let original = try readBackup(at: url)
        do {
            _ = try validateBackup(original, curriculum: curriculum)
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
        try save(candidate, to: url)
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
        let data = try JSONEncoder().encode(Envelope(version: 1, profile: profile))
        guard data.count <= maximumBackupBytes else { throw JourneyError.invalidState }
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
