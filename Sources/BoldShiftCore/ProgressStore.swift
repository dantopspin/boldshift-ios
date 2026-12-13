import Foundation

public struct RetainedRecoveryFile: Identifiable, Equatable, Sendable {
    public let id: UUID
    public let byteCount: Int
    public let modifiedAt: Date?
}

/// Single app-process writer. Do not use from a widget or extension until cross-process coordination exists.
public actor ProgressStore {
    private enum RecoveryError: Error { case healthyPrimary }
    private struct Header: Decodable { let version: Int }
    private struct Envelope: Codable { let version: Int; let profile: Profile }
    private let url: URL
    private let curriculum: Curriculum?
    private var profile: Profile

    public init(url: URL, initial: Profile? = nil, curriculum: Curriculum? = nil) throws {
        self.url = url
        self.curriculum = curriculum
        do {
            let data = try Data(contentsOf: url)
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
        var candidate = profile
        try change(&candidate)
        try candidate.validate()
        try curriculum?.validateHistory(candidate)
        try Self.save(candidate, to: url)
        profile = candidate
    }

    /// Export the authoritative, validated snapshot. The caller must warn users that
    /// exported files contain personal reflections and are not encrypted.
    public func exportBackup() throws -> Data {
        try profile.validate()
        try curriculum?.validateHistory(profile)
        return try JSONEncoder().encode(Envelope(version: 1, profile: profile))
    }

    public static func validateBackup(_ data: Data, curriculum: Curriculum? = nil) throws -> Profile {
        guard data.count <= 8 * 1024 * 1024 else { throw JourneyError.invalidState }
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
    public func restoreBackup(_ data: Data) throws {
        let candidate = try Self.validateBackup(data, curriculum: curriculum)
        try Self.save(candidate, to: url)
        profile = candidate
    }

    /// Recovery for an unreadable *existing* primary file. The original is
    /// retained in a protected sibling file before any replacement. Never use
    /// this for permission failures, missing files, or a healthy profile.
    public static func recoverDamagedPrimary(at url: URL, from backup: Data, curriculum: Curriculum) throws -> URL {
        let candidate = try validateBackup(backup, curriculum: curriculum)
        let original = try Data(contentsOf: url)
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
        try writeProtected(original, to: retained)
        try save(candidate, to: url)
        return retained
    }

    public func retainedRecoveryFiles() throws -> [RetainedRecoveryFile] {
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

    public func removeRetainedRecoveryFile(id: UUID) throws {
        guard try retainedRecoveryFiles().contains(where: { $0.id == id }) else { throw JourneyError.unavailable }
        let file = url.deletingLastPathComponent().appendingPathComponent(Self.retainedName(id))
        try FileManager.default.removeItem(at: file)
    }

    private static func retainedName(_ id: UUID) -> String {
        "progress-damaged-\(id.uuidString).json"
    }

    private static func save(_ profile: Profile, to url: URL) throws {
        let data = try JSONEncoder().encode(Envelope(version: 1, profile: profile))
        guard data.count <= 8 * 1024 * 1024 else { throw JourneyError.invalidState }
        try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        try writeProtected(data, to: url)
    }

    private static func writeProtected(_ data: Data, to url: URL) throws {
        #if os(iOS)
        try data.write(to: url, options: [.atomic, .completeFileProtection])
        #else
        try data.write(to: url, options: [.atomic])
        #endif
    }
}
