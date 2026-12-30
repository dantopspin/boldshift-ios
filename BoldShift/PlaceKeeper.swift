import SwiftUI

/// Keeps `KeptPlace` in one file beside the progress, encrypted while the phone is locked.
/// Best effort: when a write fails, the words are still on the screen in front of them.
@MainActor @Observable
final class PlaceKeeper {
    /// The step they asked a friend to do too. The only part a page watches.
    private(set) var askedStep: Int?
    @ObservationIgnored private var value = KeptPlace()
    @ObservationIgnored private var url: URL?
    @ObservationIgnored private var writing: Task<Void, Never>?
    /// What is on screen now, written down when the app goes to the background.
    @ObservationIgnored var tab: String?
    @ObservationIgnored var stepIsOpen = false

    /// Reads the file and returns the page to reopen, if they left it within the hour.
    func open(_ url: URL) -> KeptPlace.Page? {
        writing?.cancel()
        self.url = url
        let size = (try? url.resourceValues(forKeys: [.fileSizeKey]).fileSize) ?? 0
        value = KeptPlace.read(size <= KeptPlace.maximumBytes ? try? Data(contentsOf: url) : nil)
        askedStep = value.askedStep
        let page = value.takePage()
        // Taken once: a page that can't be shown is not tried again.
        if page != nil { write() }
        return page
    }

    var setup: KeptPlace.Setup? { value.setup }
    func startSetup(_ setup: KeptPlace.Setup?) { value.startSetup(setup); write() }
    func updateSetup(_ change: (inout KeptPlace.Setup) -> Void) { value.updateSetup(change); write() }

    func asked(_ step: Int?) { askedStep = step; value.askedStep = step; write() }

    func words(for key: KeptPlace.WordsKey) -> String? { value.words(for: key) }
    /// Called on every letter, so it waits for a pause before writing.
    func keep(_ text: String, for key: KeptPlace.WordsKey, saved: String = "") {
        value.keep(text, for: key, saved: saved)
        writing?.cancel()
        writing = Task {
            do { try await Task.sleep(for: .seconds(0.5)) } catch { return }
            write()
        }
    }
    func forget(_ key: KeptPlace.WordsKey) { value.forget(key); write() }

    /// The app is going to the background, and iOS may close it there.
    func leave() {
        if let tab { value.leave(tab: tab, step: stepIsOpen) }
        write()
    }

    private func write() {
        writing?.cancel()
        guard let url, let bytes = try? JSONEncoder().encode(value) else { return }
        if value == KeptPlace(), !FileManager.default.fileExists(atPath: url.path) { return }
        try? FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        try? bytes.write(to: url, options: [.atomic, .completeFileProtection])
    }

    /// Everything here goes when setup is saved, a backup replaces the progress, or data is erased.
    func clear() -> Bool {
        writing?.cancel()
        value = KeptPlace()
        askedStep = nil
        return url.map(Self.remove) ?? true
    }

    /// Deletes a small file, or empties it when it can't be deleted.
    static func remove(_ url: URL) -> Bool {
        guard FileManager.default.fileExists(atPath: url.path) else { return true }
        if (try? FileManager.default.removeItem(at: url)) != nil { return true }
        return (try? Data().write(to: url, options: [.atomic, .completeFileProtection])) != nil
    }
}
