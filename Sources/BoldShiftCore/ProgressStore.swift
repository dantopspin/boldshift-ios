import Foundation
#if canImport(ImageIO)
import ImageIO
#endif

/// A photo belongs to a particular earned completion, not just a step number.
public struct StepPhoto: Codable, Equatable, Sendable {
    public let path: Path
    public let challengeID: Int
    public let dayOrdinal: Int
    public let jpeg: Data
    public init(path: Path, challengeID: Int, dayOrdinal: Int, jpeg: Data) {
        self.path = path; self.challengeID = challengeID; self.dayOrdinal = dayOrdinal; self.jpeg = jpeg
    }
}

public struct RetainedRecoveryFile: Identifiable, Equatable, Sendable {
    public let id: UUID
    public let byteCount: Int
    public let modifiedAt: Date?
}

/// Single app-process writer. Do not use from a widget or extension until cross-process coordination exists.
public actor ProgressStore {
    public static let maximumBackupBytes = 64 * 1024 * 1024
    public static let maximumPhotoBytes = 2 * 1024 * 1024
    private static let maximumPhotoTotal = 32 * 1024 * 1024
    private static let maximumProfileBytes = 8 * 1024 * 1024
    private enum RecoveryError: Error { case healthyPrimary }
    private struct Header: Decodable { let version: Int }
    private struct Envelope: Codable {
        let version: Int
        let profile: Profile
        let photos: [StepPhoto]?
    }
    private var photos: [StepPhoto] = []
    private let url: URL
    private let curriculum: Curriculum?
    private var profile: Profile
    private var erased = false

    public init(url: URL, initial: Profile? = nil, curriculum: Curriculum? = nil) throws {
        self.url = url
        self.curriculum = curriculum
        let data: Data
        do {
            data = try Self.readBackup(at: url)
        } catch let error as CocoaError where error.code == .fileReadNoSuchFile {
            guard let initial else { throw error }
            try initial.validate()
            try curriculum?.validateHistory(initial)
            profile = initial
            try Self.save(initial, to: url)
            return
        }
        try Self.prepareDirectory(for: url)
        let envelope = try Self.decodeBackup(data, curriculum: curriculum)
        profile = envelope.profile
        photos = envelope.photos ?? []
        // Preserve the old files for recovery, never reattach them after
        // v2 is durable. Migration failure is not a missing primary.
        if envelope.version == 1, url.lastPathComponent == "progress.json" {
            do {
                photos = try Self.legacyPhotos(at: url, profile: profile)
                try Self.save(profile, photos: photos, to: url)
            } catch {
                throw JourneyError.invalidState
            }
        }
    }
    public func snapshot() -> Profile { profile }
    public func photoSnapshot() -> [StepPhoto] { erased ? [] : photos }

    /// Commit to disk first. If persistence fails, the in-memory state is unchanged.
    public func transaction(_ change: @Sendable (inout Profile) throws -> Void) throws {
        guard !erased else { throw JourneyError.unavailable }
        var candidate = profile
        try change(&candidate)
        try candidate.validate()
        try candidate.validateTransition(from: profile)
        try curriculum?.validateHistory(candidate)
        try Self.save(candidate, photos: photos, to: url)
        profile = candidate
    }

    /// Export the authoritative, validated snapshot. The caller must warn users that
    /// exported files contain personal reflections and are not encrypted.
    public func exportBackup() throws -> Data {
        guard !erased else { throw JourneyError.unavailable }
        try profile.validate()
        try curriculum?.validateHistory(profile)
        return try Self.encode(profile, photos: photos)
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
    public static func readBackup(at url: URL) throws -> Data { try readBackup(at: url, limit: maximumBackupBytes) }

    private static func readBackup(at url: URL, limit: Int) throws -> Data {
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
        let candidate = try decodeBackup(data, curriculum: curriculum)
        do {
            try openForReading(at: url).close()
            throw JourneyError.invalidState
        } catch let error as CocoaError where error.code == .fileReadNoSuchFile {
            try save(candidate.profile, photos: candidate.photos ?? [], to: url)
        }
    }

    public static func validateBackup(_ data: Data, curriculum: Curriculum? = nil) throws -> Profile {
        try decodeBackup(data, curriculum: curriculum).profile
    }

    private static func decodeBackup(_ data: Data, curriculum: Curriculum?) throws -> Envelope {
        guard data.count <= maximumBackupBytes else { throw JourneyError.invalidState }
        let decoder = JSONDecoder()
        let header = try decoder.decode(Header.self, from: data)
        guard header.version == 1 || header.version == 2 else { throw JourneyError.unsupportedVersion }
        let envelope = try decoder.decode(Envelope.self, from: data)
        guard header.version == 1 ? envelope.photos == nil : envelope.photos != nil else { throw JourneyError.invalidState }
        try envelope.profile.validate()
        try curriculum?.validateHistory(envelope.profile)
        try validatePhotos(envelope.photos ?? [], profile: envelope.profile)
        guard try JSONEncoder().encode(envelope.profile).count <= maximumProfileBytes else { throw JourneyError.invalidState }
        return envelope
    }

    private static func validatePhotos(_ photos: [StepPhoto], profile: Profile) throws {
        guard photos.count <= 180 else { throw JourneyError.invalidState }
        var seen = Set<String>(), bytes = 0
        for photo in photos {
            guard seen.insert("\(photo.path.rawValue)-\(photo.challengeID)").inserted,
                  profile.progress(for: photo.path).completions.contains(where: {
                      $0.challengeID == photo.challengeID && $0.dayOrdinal == photo.dayOrdinal
                  }), photo.jpeg.count <= maximumPhotoBytes, photo.jpeg.count >= 4,
                  photo.jpeg.starts(with: [0xff, 0xd8]), photo.jpeg.suffix(2) == Data([0xff, 0xd9])
            else { throw JourneyError.invalidState }
            bytes += photo.jpeg.count
            guard bytes <= maximumPhotoTotal else { throw JourneyError.invalidState }
            #if canImport(ImageIO)
            guard let image = CGImageSourceCreateWithData(photo.jpeg as CFData, nil),
                  let kind = CGImageSourceGetType(image), kind as String == "public.jpeg",
                  CGImageSourceGetCount(image) == 1,
                  let properties = CGImageSourceCopyPropertiesAtIndex(image, 0, nil) as? [CFString: Any],
                  let width = properties[kCGImagePropertyPixelWidth] as? Int,
                  let height = properties[kCGImagePropertyPixelHeight] as? Int,
                  (1...4800).contains(width), (1...4800).contains(height)
            else { throw JourneyError.invalidState }
            #endif
        }
    }

    private static func legacyPhotos(at url: URL, profile: Profile) throws -> [StepPhoto] {
        let folder = url.deletingLastPathComponent().appendingPathComponent("photos", isDirectory: true)
        let entries: [URL]
        do {
            let values = try folder.resourceValues(forKeys: [.isDirectoryKey, .isSymbolicLinkKey])
            guard values.isDirectory == true, values.isSymbolicLink != true else { throw JourneyError.invalidState }
            entries = try FileManager.default.contentsOfDirectory(at: folder, includingPropertiesForKeys: [.isRegularFileKey, .isSymbolicLinkKey, .contentModificationDateKey, .fileSizeKey])
        } catch let error as CocoaError where error.code == .fileNoSuchFile || error.code == .fileReadNoSuchFile {
            return []
        }
        var result: [StepPhoto] = []
        for path in Path.allCases {
            for completion in profile.progress(for: path).completions {
                guard let file = entries.first(where: { $0.lastPathComponent == "\(path.rawValue)-\(completion.challengeID).jpg" }) else { continue }
                let v = try file.resourceValues(forKeys: [.isRegularFileKey, .isSymbolicLinkKey, .contentModificationDateKey, .fileSizeKey])
                guard v.isRegularFile == true, v.isSymbolicLink != true, let size = v.fileSize,
                      size <= maximumPhotoBytes else { throw JourneyError.invalidState }
                // Do not attach an obviously older photo to a later re-completion.
                if let modified = v.contentModificationDate,
                   try DayPolicy(timezoneID: profile.timezoneID).ordinal(at: modified) < completion.dayOrdinal { continue }
                let data = try readBackup(at: file, limit: maximumPhotoBytes)
                result.append(StepPhoto(path: path, challengeID: completion.challengeID, dayOrdinal: completion.dayOrdinal, jpeg: data))
            }
        }
        try validatePhotos(result, profile: profile)
        return result
    }

    /// Completion, rating, note and optional image commit together or not at all.
    public func finishStep(_ challenge: Challenge, today: Int, entitled: Bool,
                           rating: DifficultyRating?, note: String, jpeg: Data?) throws {
        guard !erased, profile.selectedPath == challenge.path,
              curriculum?.contains(challenge) != false else { throw JourneyError.unavailable }
        var candidate = profile
        try candidate.mutate(challenge.path) { progress in
            guard try progress.complete(challenge, today: today, entitled: entitled) else { throw JourneyError.unavailable }
            if let rating { try progress.rate(challengeID: challenge.id, rating: rating) }
            try progress.reflect(challengeID: challenge.id, note: note)
        }
        var images = photos
        if let jpeg {
            images.append(StepPhoto(path: challenge.path, challengeID: challenge.id, dayOrdinal: today, jpeg: jpeg))
        }
        try candidate.validate()
        try candidate.validateTransition(from: profile)
        try curriculum?.validateHistory(candidate)
        try Self.save(candidate, photos: images, to: url)
        profile = candidate
        photos = images
    }

    /// Retrospective photo edits require the exact earned completion identity.
    public func setPhoto(path: Path, challengeID: Int, dayOrdinal: Int, jpeg: Data?) throws {
        guard !erased, profile.progress(for: path).completions.contains(where: {
            $0.challengeID == challengeID && $0.dayOrdinal == dayOrdinal
        }) else { throw JourneyError.unavailable }
        var images = photos.filter { $0.path != path || $0.challengeID != challengeID }
        if let jpeg { images.append(StepPhoto(path: path, challengeID: challengeID, dayOrdinal: dayOrdinal, jpeg: jpeg)) }
        try Self.save(profile, photos: images, to: url)
        photos = images
    }

    /// Only after explicit user confirmation. Keep the previous snapshot on disk
    /// until the replacement has been validated and persisted.
    /// Replaces progress with a valid backup. The current progress is kept first as a retained
    /// copy (listed in Recovery copies), so restoring the wrong file can be undone.
    public func restoreBackup(_ data: Data) throws {
        guard !erased else { throw JourneyError.unavailable }
        let candidate = try Self.decodeBackup(data, curriculum: curriculum)
        let current = try Self.encode(profile, photos: photos)
        try Self.prepareDirectory(for: url)
        try Self.writeProtected(current, to: url.deletingLastPathComponent().appendingPathComponent(Self.retainedName(UUID())))
        try Self.save(candidate.profile, photos: candidate.photos ?? [], to: url)
        profile = candidate.profile
        photos = candidate.photos ?? []
    }

    /// Recovery for an unreadable *existing* primary file. The original is
    /// retained in a protected sibling file before any replacement. Never use
    /// this for permission failures, missing files, or a healthy profile.
    public static func recoverDamagedPrimary(at url: URL, from backup: Data, curriculum: Curriculum) throws -> URL {
        let candidate = try decodeBackup(backup, curriculum: curriculum)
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
        try save(candidate.profile, photos: candidate.photos ?? [], to: url)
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
        photos = []
    }

    /// Also usable when the primary cannot be decoded. Only the exact primary
    /// and app-generated recovery filenames and legacy photos directory are removed, never the parent directory.
    public static func eraseOwnedFiles(at url: URL) throws {
        let directory = url.deletingLastPathComponent()
        let entries: [URL]
        do {
            entries = try FileManager.default.contentsOfDirectory(at: directory, includingPropertiesForKeys: nil)
        } catch let error as CocoaError where error.code == .fileNoSuchFile || error.code == .fileReadNoSuchFile {
            return
        }
        // Legacy photo directory is app-owned. Reject links; do not report
        // success if removing it fails. Primary remains intact until last.
        if let folder = entries.first(where: { $0.lastPathComponent == "photos" }) {
            let values = try folder.resourceValues(forKeys: [.isDirectoryKey, .isSymbolicLinkKey])
            guard values.isDirectory == true, values.isSymbolicLink != true else { throw JourneyError.invalidState }
            try FileManager.default.removeItem(at: folder)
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

    private static func encode(_ profile: Profile, photos: [StepPhoto]) throws -> Data {
        guard try JSONEncoder().encode(profile).count <= maximumProfileBytes else { throw JourneyError.invalidState }
        try validatePhotos(photos, profile: profile)
        let data = try JSONEncoder().encode(Envelope(version: 2, profile: profile, photos: photos))
        guard data.count <= maximumBackupBytes else { throw JourneyError.invalidState }
        return data
    }
    private static func save(_ profile: Profile, photos: [StepPhoto] = [], to url: URL) throws {
        let data = try encode(profile, photos: photos)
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
