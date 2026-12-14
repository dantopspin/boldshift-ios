import SwiftUI
import Speech
import AVFoundation

/// On-device dictation for journal notes (adapted from RecorderUI): hold to speak, slide
/// left to cancel, 30 s at most. Speech is recognised on this iPhone only; no audio is
/// recorded or saved, and nothing leaves the device.
@MainActor @Observable final class Dictation {
    enum Status: Equatable { case idle, listening, denied }
    private(set) var status: Status = .idle
    private(set) var transcript = ""
    private(set) var seconds = 0
    /// Created only when listening starts: building it stalls the main thread for ~1 s.
    private var recognizer: SFSpeechRecognizer?
    private let engine = AVAudioEngine()
    private var task: SFSpeechRecognitionTask?
    private var request: SFSpeechAudioBufferRecognitionRequest?
    private var timer: Task<Void, Never>?

    static let limit = 30
    /// Only offered where recognition can run on the device itself. Checked off the main thread.
    static func checkAvailable() async -> Bool {
        await Task.detached(priority: .utility) { SFSpeechRecognizer()?.supportsOnDeviceRecognition == true }.value
    }

    func start() async {
        guard status == .idle else { return }
        if recognizer == nil { recognizer = SFSpeechRecognizer() }
        guard recognizer?.supportsOnDeviceRecognition == true else { return }
        let speech = await withCheckedContinuation { continuation in
            SFSpeechRecognizer.requestAuthorization { continuation.resume(returning: $0) }
        }
        guard speech == .authorized, await AVAudioApplication.requestRecordPermission() else {
            status = .denied
            return
        }
        do {
            let session = AVAudioSession.sharedInstance()
            try session.setCategory(.record, mode: .measurement, options: .duckOthers)
            try session.setActive(true, options: .notifyOthersOnDeactivation)
            let request = SFSpeechAudioBufferRecognitionRequest()
            request.requiresOnDeviceRecognition = true
            request.shouldReportPartialResults = true
            self.request = request
            let input = engine.inputNode
            nonisolated(unsafe) let buffered = request
            input.installTap(onBus: 0, bufferSize: 1024, format: input.outputFormat(forBus: 0)) { buffer, _ in
                buffered.append(buffer)
            }
            engine.prepare()
            try engine.start()
            transcript = ""
            seconds = 0
            status = .listening
            task = recognizer?.recognitionTask(with: request) { [weak self] result, _ in
                let text = result?.bestTranscription.formattedString
                Task { @MainActor in if let text { self?.transcript = text } }
            }
            timer = Task { [weak self] in
                while true {
                    do { try await Task.sleep(for: .seconds(1)) } catch { return }
                    guard let self, self.status == .listening else { return }
                    self.seconds += 1
                    if self.seconds >= Self.limit { _ = self.stop(keep: true); return }
                }
            }
        } catch {
            _ = stop(keep: false)
        }
    }

    /// Stops listening and returns the words heard, or nil when cancelled.
    @discardableResult func stop(keep: Bool) -> String? {
        timer?.cancel()
        if engine.isRunning { engine.stop() }
        engine.inputNode.removeTap(onBus: 0)
        request?.endAudio()
        task?.cancel()
        task = nil
        request = nil
        try? AVAudioSession.sharedInstance().setActive(false, options: .notifyOthersOnDeactivation)
        let heard = transcript.trimmingCharacters(in: .whitespacesAndNewlines)
        if status == .listening { status = .idle }
        return keep && !heard.isEmpty ? heard : nil
    }
}

/// Hold the mic to speak; slide left to cancel; release to add the words to the note.
struct DictationButton: View {
    let path: Path
    let onText: (String) -> Void
    @State private var dictation = Dictation()
    @State private var available = false
    @State private var slide: CGFloat = 0
    @State private var pressed = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    private var cancelling: Bool { slide < -80 }

    var body: some View {
        Group { if available { control } }
            .task { available = await Dictation.checkAvailable() }
    }

    @ViewBuilder private var control: some View {
        if available {
            VStack(alignment: .leading, spacing: Metrics.small) {
                HStack(spacing: Metrics.medium) {
                    Image(systemName: "mic.fill")
                        .font(.title3.weight(.bold))
                        .foregroundStyle(Palette.onAction)
                        .frame(width: 56, height: 56)
                        .background(cancelling ? Palette.disabledMark : Palette.action(for: path), in: Circle())
                        .scaleEffect(pressed && !reduceMotion ? 1.12 : 1)
                        .offset(x: max(slide, -100))
                        .gesture(DragGesture(minimumDistance: 0)
                            .onChanged { value in
                                if !pressed {
                                    pressed = true
                                    Task { await dictation.start() }
                                }
                                slide = min(0, value.translation.width)
                            }
                            .onEnded { _ in
                                if let text = dictation.stop(keep: !cancelling) { onText(text) }
                                pressed = false
                                slide = 0
                            })
                        .animation(reduceMotion ? nil : Motion.snappy, value: pressed)
                        .accessibilityLabel("Dictate")
                        .accessibilityHint("Touch and hold to speak your note. Release to add it.")
                    VStack(alignment: .leading, spacing: 2) {
                        if dictation.status == .listening {
                            Text(cancelling ? "Release to cancel" : "Listening · \(dictation.seconds) s of \(Dictation.limit)")
                                .typography(.label)
                                .foregroundStyle(cancelling ? Palette.inkSecondary : Palette.action(for: path))
                            Text(dictation.transcript.isEmpty ? String(localized: "‹ Slide to cancel") : dictation.transcript)
                                .typography(.caption).foregroundStyle(Palette.inkSecondary).lineLimit(2)
                        } else {
                            Text("Hold to speak").typography(.label)
                            Text(dictation.status == .denied
                                 ? String(localized: "Microphone or speech access is off. You can turn it on in Settings.")
                                 : String(localized: "Turned into text on this iPhone. Nothing is recorded or saved."))
                                .typography(.caption).foregroundStyle(Palette.inkSecondary)
                        }
                    }
                }
            }
            .haptic(.impact(weight: .light), trigger: pressed) { _, new in new }
        }
    }
}
