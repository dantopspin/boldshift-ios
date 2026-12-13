import Foundation

/// Single app-process writer. Do not use from a widget or extension until cross-process coordination exists.
public actor ProgressStore {
    private struct Envelope: Codable { let version: Int; let profile: Profile }
    private let url: URL
    private var profile: Profile

    public init(url: URL, initial: Profile? = nil) throws {
        self.url = url
        do {
            let data = try Data(contentsOf: url)
            let envelope = try JSONDecoder().decode(Envelope.self, from: data)
            guard envelope.version == 1 else { throw JourneyError.unsupportedVersion }
            try envelope.profile.validate()
            profile = envelope.profile
        } catch let error as CocoaError where error.code == .fileReadNoSuchFile {
            guard let initial else { throw error }
            try initial.validate()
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
        try Self.save(candidate, to: url)
        profile = candidate
    }

    private static func save(_ profile: Profile, to url: URL) throws {
        let data = try JSONEncoder().encode(Envelope(version: 1, profile: profile))
        try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        try data.write(to: url, options: [.atomic])
    }
}
