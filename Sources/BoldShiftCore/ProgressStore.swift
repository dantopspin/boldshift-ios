import Foundation
import CryptoKit
import ImageIO
import CoreGraphics
import UniformTypeIdentifiers

public struct RetainedRecoveryFile: Identifiable, Equatable, Sendable {
    public let id: UUID
    public let byteCount: Int
    public let modifiedAt: Date?
    /// A validated local manifest retained when a complete portable archive could not be made.
    public let requiresLocalPhotos: Bool
}

public struct RestoreOutcome: Equatable, Sendable {
    public let retainedLocalManifest: Bool
    public let unavailablePhotoCount: Int
}

/// Single app-process writer. Do not use from a widget or extension until cross-process coordination exists.
public actor ProgressStore {
    public static let maximumBackupBytes = 64 * 1024 * 1024
    public static let maximumNewPhotoBytes = 192 * 1024
    private static let maximumLegacyPhotoBytes = 8 * 1024 * 1024
    // Older renderers used the screen scale (up to 3x 1600 pt). Bound even a tiny
    // compressed input before ImageIO is allowed to decode it.
    private static let maximumLegacyPhotoDimension = 4800
    private static let maximumNewPhotoDimension = 1600
    // Version 1 saved photos at screen scale: up to 4801 px after rounding, and past
    // 8 MB when grainy. Accept those originals only to shrink them during migration.
    private static let maximumOriginalPhotoBytes = 32 * 1024 * 1024
    private static let maximumOriginalPhotoDimension = 6000
    private static let maximumProfileBytes = 8 * 1024 * 1024
    private enum RecoveryError: Error { case healthyPrimary }
    private static let currentVersion = 6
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
    /// The main file was missing or damaged at launch, and its second copy opened instead.
    public private(set) var openedSecondCopy = false
    public private(set) var recoveredMissingPortrait = false

    public init(url: URL, initial: Profile? = nil, curriculum: Curriculum? = nil) throws {
        self.url = url
        self.curriculum = curriculum
        let data: Data
        do {
            data = try Self.boundedRead(at: url, limit: Self.maximumProfileBytes)
        } catch let error as CocoaError where error.code == .fileReadNoSuchFile {
            // A missing file with a second copy beside it is a loss, never a first launch.
            if let copy = try Self.secondCopy(of: url, curriculum: curriculum) {
                try Self.save(copy.profile, to: url)
                profile = copy.profile
                recoveredMissingPortrait = copy.missingPortrait
                openedSecondCopy = true
                return
            }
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
            Self.includeInDeviceBackup(url.deletingLastPathComponent().appendingPathComponent("photos", isDirectory: true))
            let envelope: Envelope
            do {
                envelope = try Self.decode(data, curriculum: curriculum, external: false)
            } catch JourneyError.unsupportedVersion {
                // A newer app wrote this. It isn't damaged, so nothing may replace it.
                throw JourneyError.unsupportedVersion
            } catch {
                guard let copy = try? Self.secondCopy(of: url, curriculum: curriculum) else { throw error }
                // Keep the unreadable bytes before anything takes their place.
                try Self.writeProtected(data, to: url.deletingLastPathComponent().appendingPathComponent(Self.retainedName(UUID())))
                try Self.save(copy.profile, to: url)
                profile = copy.profile
                recoveredMissingPortrait = copy.missingPortrait
                openedSecondCopy = true
                return
            }
            var loaded = envelope.profile
            if envelope.version == 1 {
                let migrated = try Self.migrateLegacyPhotos(loaded, at: url)
                loaded = migrated.profile
                legacyPhotoIssues = migrated.skipped
                try Self.save(loaded, to: url)
            } else if envelope.version < Self.currentVersion {
                // V4 protects event plans and personal profile fields from V3 readers, and V5
                // earlier events, repeat plans and lesson lines from V4 readers. V6
                // protects flexible preparation programs from readers that would lose their type.
                // Everything is already read, so a full disk only delays this to the next save.
                try? Self.save(loaded, to: url)
            } else {
                // Repair a missing, stale or interrupted second copy using the authoritative bytes.
                // This also handles older versions that did not mark a failed copy refresh.
                Self.repairSecondCopy(data, beside: url)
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
            guard Self.validJPEG(photo, limit: Self.maximumNewPhotoBytes, maximumDimension: Self.maximumNewPhotoDimension) else { throw JourneyError.invalidState }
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

    public enum PortraitChange: Sendable { case keep, remove, replace(Data) }

    /// Saves the name, the goal and the picture together or not at all. A picture that was
    /// replaced or removed is deleted once the change is safely saved.
    public func setPerson(name: String, goal: String, portrait: PortraitChange) throws {
        let old = profile.person.photoID
        var bytes: Data?
        if case .replace(let data) = portrait { bytes = data }
        try transactionWithPhoto(bytes) { profile, id in
            var kept: UUID?
            if case .keep = portrait { kept = old }
            try profile.setPerson(Person(name: name, goal: goal, photoID: id ?? kept))
        }
        if let old, !profile.photoIDs.contains(old) {
            try? FileManager.default.removeItem(at: Self.photoURL(id: old, beside: url))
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
        let data = try JSONEncoder().encode(Envelope(version: currentVersion, profile: profile, photos: photos))
        guard data.count <= maximumBackupBytes else { throw JourneyError.invalidState }
        return data
    }

    private static func validJPEG(_ data: Data, limit: Int, maximumDimension: Int = ProgressStore.maximumLegacyPhotoDimension) -> Bool {
        jpegThumbnail(data, limit: limit, maximumDimension: maximumDimension) != nil
    }

    private static func jpegThumbnail(_ data: Data, limit: Int, maximumDimension: Int, pixels: Int = ProgressStore.maximumNewPhotoDimension) -> CGImage? {
        guard (4...limit).contains(data.count), data.starts(with: [0xff, 0xd8]),
              data.suffix(2).elementsEqual([0xff, 0xd9]),
              let source = CGImageSourceCreateWithData(data as CFData, [kCGImageSourceShouldCache: false] as CFDictionary),
              (CGImageSourceGetType(source) as String?) == UTType.jpeg.identifier,
              CGImageSourceGetCount(source) == 1,
              let properties = CGImageSourceCopyPropertiesAtIndex(source, 0, nil) as? [CFString: Any],
              let width = (properties[kCGImagePropertyPixelWidth] as? NSNumber)?.intValue,
              let height = (properties[kCGImagePropertyPixelHeight] as? NSNumber)?.intValue,
              (1...maximumDimension).contains(width), (1...maximumDimension).contains(height),
              CGImageSourceGetStatusAtIndex(source, 0) == .statusComplete else { return nil }
        // Force a bounded decoder to read the image rather than accepting marker-only bytes.
        let decoded = CGImageSourceCreateThumbnailAtIndex(source, 0, [
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceThumbnailMaxPixelSize: min(max(1, pixels), maximumNewPhotoDimension),
            kCGImageSourceCreateThumbnailWithTransform: true,
            kCGImageSourceShouldCacheImmediately: true
        ] as CFDictionary)
        guard CGImageSourceGetStatusAtIndex(source, 0) == .statusComplete else { return nil }
        return decoded
    }

    /// Read and validate the local attachment before the UI decodes it.
    public static func readPhoto(id: UUID, beside primary: URL) throws -> Data {
        let data = try boundedRead(at: photoURL(id: id, beside: primary), limit: maximumLegacyPhotoBytes)
        guard validJPEG(data, limit: maximumLegacyPhotoBytes) else { throw JourneyError.invalidState }
        return data
    }

    /// Bounded display thumbnail, validated and decoded once.
    public static func photoPreview(id: UUID, beside primary: URL, pixels: Int = 1600) -> CGImage? {
        guard let data = try? boundedRead(at: photoURL(id: id, beside: primary), limit: maximumLegacyPhotoBytes) else { return nil }
        return jpegThumbnail(data, limit: maximumLegacyPhotoBytes, maximumDimension: maximumLegacyPhotoDimension, pixels: pixels)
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

    /// A version 1 photo at the size new photos use, so every memory fits in one backup.
    /// Bytes already within the limits are kept exactly; nil means the image is unreadable.
    static func compactPhoto(_ data: Data) -> Data? {
        if validJPEG(data, limit: maximumNewPhotoBytes, maximumDimension: maximumNewPhotoDimension) { return data }
        guard let image = jpegThumbnail(data, limit: maximumOriginalPhotoBytes,
                                        maximumDimension: maximumOriginalPhotoDimension) else { return nil }
        for size in [maximumNewPhotoDimension, 1200, 900, 640, 320] {
            for quality in [0.75, 0.55, 0.35] {
                let output = NSMutableData()
                guard let destination = CGImageDestinationCreateWithData(output, UTType.jpeg.identifier as CFString, 1, nil) else { return nil }
                CGImageDestinationAddImage(destination, image, [
                    kCGImageDestinationLossyCompressionQuality: quality,
                    kCGImageDestinationImageMaxPixelSize: size
                ] as CFDictionary)
                guard CGImageDestinationFinalize(destination) else { return nil }
                let result = output as Data
                if validJPEG(result, limit: maximumNewPhotoBytes, maximumDimension: maximumNewPhotoDimension) { return result }
            }
        }
        return nil
    }

    private static func migrateLegacyPhotos(_ original: Profile, at url: URL) throws -> (profile: Profile, skipped: Int) {
        var candidate = original
        var skipped = 0
        for path in Path.allCases {
            for completion in original.progress(for: path).completions where completion.photoID == nil {
                let source = url.deletingLastPathComponent().appendingPathComponent("photos", isDirectory: true)
                    .appendingPathComponent("\(path.rawValue)-\(completion.challengeID).jpg")
                guard FileManager.default.fileExists(atPath: source.path) else { continue }
                guard let original = try? boundedRead(at: source, limit: maximumOriginalPhotoBytes),
                      let data = autoreleasepool(invoking: { compactPhoto(original) }) else {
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
            let installed = try installPhotos(envelope, at: url)
            try save(installed, to: url)
        }
    }

    public static func validateBackup(_ data: Data, curriculum: Curriculum? = nil) throws -> Profile {
        try decode(data, curriculum: curriculum, external: true).profile
    }

    /// Read and inspect a user-chosen file away from the UI actor. Keep scoped
    /// access for the full read, but never grant write authority to this path.
    public static func inspectBackup(at url: URL, curriculum: Curriculum) async throws -> (data: Data, completed: Int) {
        try Task.checkCancellation()
        let scoped = url.startAccessingSecurityScopedResource()
        defer { if scoped { url.stopAccessingSecurityScopedResource() } }
        let data = try readBackup(at: url)
        let profile = try validateBackup(data, curriculum: curriculum)
        try Task.checkCancellation()
        return (data, Path.allCases.reduce(0) { $0 + profile.progress(for: $1).completedCount })
    }

    private static func decode(_ data: Data, curriculum: Curriculum?, external: Bool) throws -> Envelope {
        guard data.count <= maximumBackupBytes else { throw JourneyError.invalidState }
        let decoder = JSONDecoder()
        let header = try decoder.decode(Header.self, from: data)
        guard (1...currentVersion).contains(header.version) else { throw JourneyError.unsupportedVersion }
        let envelope = try decoder.decode(Envelope.self, from: data)
        guard header.version >= 6 || !envelope.profile.repeatPlans.contains(where: { $0.programLength != nil }) else {
            throw JourneyError.invalidState
        }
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

    private static func installPhotos(_ envelope: Envelope, at url: URL) throws -> Profile {
        var mapping: [UUID: UUID] = [:]
        for id in envelope.profile.photoIDs {
            guard let data = envelope.photos?[id.uuidString] else { throw JourneyError.invalidState }
            let target = photoURL(id: id, beside: url)
            if FileManager.default.fileExists(atPath: target.path),
               (try? boundedRead(at: target, limit: maximumLegacyPhotoBytes)) != data {
                // Preserve conflicting bytes (including corrupt files). A restore can
                // still use the verified incoming image under a fresh immutable ID.
                let replacement = UUID()
                try installPhoto(data, id: replacement, beside: url)
                mapping[id] = replacement
            } else {
                try installPhoto(data, id: id, beside: url)
            }
        }
        return try envelope.profile.remappingPhotosForRestore(mapping)
    }

    /// Retain a complete portable copy when possible. If an attachment is missing,
    /// corrupt or too large, keep the original validated manifest and the unchanged
    /// attachment directory instead. Local manifests never pass external validation.
    private func retainCurrent() throws -> Bool {
        let archive: Data
        let local: Bool
        do {
            archive = try Self.export(profile, at: url, curriculum: curriculum)
            local = false
        } catch {
            try profile.validate()
            try curriculum?.validateHistory(profile)
            archive = try Self.manifestData(profile)
            local = true
        }
        try Self.prepareDirectory(for: url)
        let target = url.deletingLastPathComponent().appendingPathComponent(Self.retainedName(UUID(), local: local))
        try Self.writeProtected(archive, to: target)
        return local
    }

    /// Only after explicit user confirmation. Validate and preserve the current
    /// snapshot before publishing a replacement; no existing attachment is overwritten.
    @discardableResult public func restoreBackup(_ data: Data) throws -> RestoreOutcome {
        guard !erased else { throw JourneyError.unavailable }
        let envelope = try Self.decode(data, curriculum: curriculum, external: true)
        let local = try retainCurrent()
        let installed = try Self.installPhotos(envelope, at: url)
        try Self.save(installed, to: url)
        profile = installed
        return RestoreOutcome(retainedLocalManifest: local, unavailablePhotoCount: 0)
    }

    /// Local manifests can restore the earned history and the still-readable
    /// attachments, including a formerly missing file repaired by a later restore.
    /// The user is told that unavailable attachments remain unavailable.
    @discardableResult public func restoreRetainedCopy(id: UUID) throws -> RestoreOutcome {
        guard let file = try retainedRecoveryFiles().first(where: { $0.id == id }) else { throw JourneyError.unavailable }
        let data = try retainedRecoveryData(id: id)
        guard file.requiresLocalPhotos else { return try restoreBackup(data) }
        let envelope = try Self.decode(data, curriculum: curriculum, external: false)
        guard (2...Self.currentVersion).contains(envelope.version) else { throw JourneyError.invalidState }
        // A picture they have since replaced is gone for good; without this the profile would
        // point at a missing file and no backup could be made.
        var restored = envelope.profile
        if let id = restored.person.photoID, (try? Self.readPhoto(id: id, beside: url)) == nil {
            try restored.setPerson(Person(name: restored.person.name ?? "", goal: restored.person.goal ?? ""))
        }
        let count = restored.photoIDs.reduce(0) { total, photoID in
            total + ((try? Self.readPhoto(id: photoID, beside: url)) == nil ? 1 : 0)
        }
        let local = try retainCurrent()
        try Self.save(restored, to: url)
        profile = restored
        return RestoreOutcome(retainedLocalManifest: local, unavailablePhotoCount: count)
    }

    /// Recovery for an unreadable *existing* primary file. The original is
    /// retained in a protected sibling file before any replacement. Never use
    /// this for permission failures, ordinary first launch, or a healthy profile.
    /// A missing primary with a pending recovery fence is also recoverable here.
    public static func recoverDamagedPrimary(at url: URL, from backup: Data, curriculum: Curriculum) throws -> URL {
        let envelope = try decode(backup, curriculum: curriculum, external: true)
        let original: Data
        do {
            original = try boundedRead(at: url, limit: maximumProfileBytes)
        } catch let error as CocoaError where error.code == .fileReadNoSuchFile {
            // A pending fence means missing progress is a recovery, not onboarding.
            // The user explicitly selected a valid portable backup; keep any stale
            // bytes as diagnostic recovery material, never restore them automatically.
            guard FileManager.default.fileExists(atPath: pendingCopyURL(for: url).path) else { throw error }
            if let bytes = try? boundedRead(at: secondCopyURL(for: url), limit: maximumProfileBytes) {
                original = bytes
            } else {
                original = try boundedRead(at: pendingCopyURL(for: url), limit: maximumProfileBytes)
            }
            let retained = url.deletingLastPathComponent().appendingPathComponent(Self.retainedName(UUID()))
            try prepareDirectory(for: url)
            try writeProtected(original, to: retained)
            let installed = try installPhotos(envelope, at: url)
            try save(installed, to: url)
            return retained
        }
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
        let installed = try installPhotos(envelope, at: url)
        try save(installed, to: url)
        return retained
    }

    public func retainedRecoveryFiles() throws -> [RetainedRecoveryFile] {
        guard !erased else { throw JourneyError.unavailable }
        let keys: Set<URLResourceKey> = [.isRegularFileKey, .isSymbolicLinkKey, .fileSizeKey, .contentModificationDateKey]
        let files = try FileManager.default.contentsOfDirectory(at: url.deletingLastPathComponent(),
                                                                includingPropertiesForKeys: Array(keys))
        return try files.compactMap { file -> RetainedRecoveryFile? in
            guard let item = Self.retainedIdentity(file.lastPathComponent) else { return nil }
            let values = try file.resourceValues(forKeys: keys)
            guard values.isRegularFile == true, values.isSymbolicLink != true else { return nil }
            return RetainedRecoveryFile(id: item.id, byteCount: values.fileSize ?? 0,
                                        modifiedAt: values.contentModificationDate, requiresLocalPhotos: item.local)
        }.sorted { ($0.modifiedAt ?? .distantPast) > ($1.modifiedAt ?? .distantPast) }
    }

    /// The bytes of one retained copy, so it can be restored (through `restoreBackup`, which
    /// validates it and keeps the current progress as a copy first).
    public func retainedRecoveryData(id: UUID) throws -> Data {
        guard let file = try retainedRecoveryFiles().first(where: { $0.id == id }) else { throw JourneyError.unavailable }
        return try Self.readBackup(at: url.deletingLastPathComponent().appendingPathComponent(Self.retainedName(id, local: file.requiresLocalPhotos)))
    }

    public func removeRetainedRecoveryFile(id: UUID) throws {
        guard let item = try retainedRecoveryFiles().first(where: { $0.id == id }) else { throw JourneyError.unavailable }
        let file = url.deletingLastPathComponent().appendingPathComponent(Self.retainedName(id, local: item.requiresLocalPhotos))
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
            guard retainedIdentity(file.lastPathComponent) != nil else { continue }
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
        // The second copy goes before the main file, or an interrupted erase would bring it back.
        for name in [secondCopyURL(for: url).lastPathComponent, pendingCopyURL(for: url).lastPathComponent, url.lastPathComponent] {
            guard let file = entries.first(where: { $0.lastPathComponent == name }) else { continue }
            let values = try file.resourceValues(forKeys: [.isRegularFileKey, .isSymbolicLinkKey])
            guard values.isRegularFile == true, values.isSymbolicLink != true else {
                throw JourneyError.invalidState
            }
            try FileManager.default.removeItem(at: file)
        }
    }

    private static func retainedName(_ id: UUID, local: Bool = false) -> String {
        (local ? "progress-local-" : "progress-damaged-") + id.uuidString + ".json"
    }

    private static func retainedIdentity(_ name: String) -> (id: UUID, local: Bool)? {
        for local in [false, true] {
            let prefix = local ? "progress-local-" : "progress-damaged-"
            if name.hasPrefix(prefix), name.hasSuffix(".json"),
               let id = UUID(uuidString: String(name.dropFirst(prefix.count).dropLast(5))),
               name == retainedName(id, local: local) { return (id, local) }
        }
        return nil
    }

    private static func manifestData(_ profile: Profile) throws -> Data {
        let data = try JSONEncoder().encode(Envelope(version: currentVersion, profile: profile))
        guard data.count <= maximumProfileBytes else { throw JourneyError.invalidState }
        return data
    }

    private static func save(_ profile: Profile, to url: URL) throws {
        let data = try manifestData(profile)
        try prepareDirectory(for: url)
        // Fence recovery before committing the authoritative write. If the second
        // copy cannot be refreshed, its old bytes must never be opened automatically.
        let pending = pendingCopyURL(for: url)
        let hadPrimary = FileManager.default.fileExists(atPath: url.path)
        let hadCopy = FileManager.default.fileExists(atPath: secondCopyURL(for: url).path)
        let hadPending = FileManager.default.fileExists(atPath: pending.path)
        try writeProtected(Data(SHA256.hash(data: data)), to: pending)
        do {
            try writeProtected(data, to: url)
        } catch {
            // A failed first-ever save must remain retryable. Existing data, and
            // the fence on an interrupted existing save, are never discarded.
            if !hadPrimary && !hadCopy && !hadPending { try? FileManager.default.removeItem(at: pending) }
            throw error
        }
        // Progress is already committed; a failed copy refresh is not a failed
        // mutation. Leave the digest in place until the exact bytes are available.
        do {
            try writeProtected(data, to: secondCopyURL(for: url))
            try? FileManager.default.removeItem(at: pending)
        } catch {}
    }

    /// The fence contains only a digest of the intended manifest, never user data.
    static func pendingCopyURL(for url: URL) -> URL {
        url.deletingLastPathComponent().appendingPathComponent(url.deletingPathExtension().lastPathComponent + "-copy-pending")
    }

    static func secondCopyURL(for url: URL) -> URL {
        url.deletingLastPathComponent().appendingPathComponent(url.deletingPathExtension().lastPathComponent + "-copy.json")
    }

    private static func pendingDigest(beside url: URL) throws -> Data? {
        do {
            let data = try boundedRead(at: pendingCopyURL(for: url), limit: 32)
            guard data.count == 32 else { throw JourneyError.invalidState }
            return data
        } catch let error as CocoaError where error.code == .fileReadNoSuchFile {
            return nil
        }
    }

    private static func repairSecondCopy(_ data: Data, beside url: URL) {
        let copy = secondCopyURL(for: url)
        let pending = pendingCopyURL(for: url)
        do {
            if (try? boundedRead(at: copy, limit: maximumProfileBytes)) != data {
                // A valid primary allows us to replace a stale fence too.
                try writeProtected(Data(SHA256.hash(data: data)), to: pending)
                try writeProtected(data, to: copy)
            }
            // A failed cleanup is harmless: a matching digest also permits recovery.
            try? FileManager.default.removeItem(at: pending)
        } catch {
            // The primary is already committed; the fence prevents stale recovery.
        }
    }

    /// Nil only for a truly absent copy with no evidence of an interrupted write.
    private static func secondCopy(of url: URL, curriculum: Curriculum?) throws -> (profile: Profile, missingPortrait: Bool)? {
        let pending = try pendingDigest(beside: url)
        let data: Data
        do {
            data = try boundedRead(at: secondCopyURL(for: url), limit: maximumProfileBytes)
        } catch let error as CocoaError where error.code == .fileReadNoSuchFile {
            if pending != nil { throw JourneyError.invalidState }
            return nil
        }
        if let pending, pending != Data(SHA256.hash(data: data)) { throw JourneyError.invalidState }
        let envelope = try decode(data, curriculum: curriculum, external: false)
        guard (2...currentVersion).contains(envelope.version) else { throw JourneyError.invalidState }
        // Before V4 there was no fence. A replaced portrait may be missing from
        // an older second copy. Keep the person's name/goal, not a broken reference.
        var restored = envelope.profile
        if let id = restored.person.photoID {
            do { _ = try readPhoto(id: id, beside: url) }
            catch let error as CocoaError where error.code == .fileReadNoSuchFile {
                try restored.setPerson(Person(name: restored.person.name ?? "", goal: restored.person.goal ?? ""))
            } catch JourneyError.invalidState {
                // Corrupt JPEG bytes are not a usable portrait.
                try restored.setPerson(Person(name: restored.person.name ?? "", goal: restored.person.goal ?? ""))
            }
        }
        return (restored, restored.person.photoID != envelope.profile.person.photoID)
    }

    private static func prepareDirectory(for url: URL) throws {
        let directoryURL = url.deletingLastPathComponent()
        try FileManager.default.createDirectory(at: directoryURL, withIntermediateDirectories: true)
        includeInDeviceBackup(directoryURL)
    }

    /// Progress belongs in the owner's own iPhone backup, so it follows them to a new phone.
    /// Earlier versions left the folder out, and that mark stays on the folder until it's cleared.
    private static func includeInDeviceBackup(_ folder: URL) {
        var folder = folder
        guard (try? folder.resourceValues(forKeys: [.isExcludedFromBackupKey]))?.isExcludedFromBackup == true else { return }
        var values = URLResourceValues()
        values.isExcludedFromBackup = false
        // Saving matters more than the mark, so a failure here never stops a save.
        try? folder.setResourceValues(values)
    }

    private static func writeProtected(_ data: Data, to url: URL) throws {
        #if os(iOS)
        try data.write(to: url, options: [.atomic, .completeFileProtection])
        #else
        try data.write(to: url, options: [.atomic])
        #endif
    }
}
