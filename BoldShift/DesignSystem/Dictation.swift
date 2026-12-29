import SwiftUI
import Speech
import AVFoundation

/// On-device dictation for journal notes (adapted from RecorderUI): hold to speak, slide
/// left to cancel, 30 s at most. Speech is recognised on this iPhone only; no audio is
/// recorded or saved, and nothing leaves the device.
@MainActor @Observable final class Dictation {
    enum Status: Equatable { case idle, requesting, listening, denied }
    private(set) var status: Status = .idle
    private(set) var transcript = ""
    private(set) var seconds = 0
    /// Created only when listening starts: building it stalls the main thread for ~1 s.
    private var recognizer: SFSpeechRecognizer?
    private let engine = AVAudioEngine()
    private var task: SFSpeechRecognitionTask?
    private var request: SFSpeechAudioBufferRecognitionRequest?
    private var timer: Task<Void, Never>?
    private var lifecycle = InteractionRequest()
    private var tapInstalled = false
    private var sessionActive = false
    private var recordingOwner: UUID?

    static let limit = 30
    /// Only offered where recognition can run on the device itself. Checked off the main thread.
    static func checkAvailable() async -> Bool {
        await Task.detached(priority: .utility) { SFSpeechRecognizer()?.supportsOnDeviceRecognition == true }.value
    }

    /// Reserve synchronously during the gesture, before the Task can be scheduled.
    func reserve() -> UUID? {
        guard status == .idle || status == .denied else { return nil }
        let token = lifecycle.begin()
        status = .requesting
        transcript = ""
        seconds = 0
        return token
    }

    private func stillCurrent(_ token: UUID) -> Bool {
        guard lifecycle.accepts(token) else { return false }
        if Task.isCancelled { _ = stop(keep: false); return false }
        return true
    }

    func start(token: UUID, onTimeout: @escaping @MainActor (String?) -> Void) async {
        guard stillCurrent(token) else { return }
        if recognizer == nil { recognizer = SFSpeechRecognizer() }
        guard recognizer?.supportsOnDeviceRecognition == true else { _ = stop(keep: false); return }
        let speech = await withCheckedContinuation { continuation in
            SFSpeechRecognizer.requestAuthorization { continuation.resume(returning: $0) }
        }
        guard stillCurrent(token) else { return }
        guard speech == .authorized else { lifecycle.cancel(); status = .denied; return }
        let microphone = await AVAudioApplication.requestRecordPermission()
        guard stillCurrent(token) else { return }
        guard microphone else { lifecycle.cancel(); status = .denied; return }
        guard SoundPlayer.shared.beginRecording(owner: token) else { _ = stop(keep: false); return }
        recordingOwner = token
        do {
            let session = AVAudioSession.sharedInstance()
            try session.setCategory(.record, mode: .measurement, options: .duckOthers)
            try session.setActive(true, options: .notifyOthersOnDeactivation)
            sessionActive = true
            let request = SFSpeechAudioBufferRecognitionRequest()
            request.requiresOnDeviceRecognition = true
            request.shouldReportPartialResults = true
            self.request = request
            let input = engine.inputNode
            let format = input.outputFormat(forBus: 0)
            guard format.sampleRate > 0, format.channelCount > 0 else { _ = stop(keep: false); return }
            nonisolated(unsafe) let buffered = request
            input.installTap(onBus: 0, bufferSize: 1024, format: format) { buffer, _ in
                buffered.append(buffer)
            }
            tapInstalled = true
            engine.prepare()
            try engine.start()
            status = .listening
            task = recognizer?.recognitionTask(with: request) { [weak self] result, error in
                let text = result?.bestTranscription.formattedString
                let ended = error != nil || result?.isFinal == true
                Task { @MainActor in
                    guard let self, self.lifecycle.accepts(token), self.status == .listening else { return }
                    if let text { self.transcript = text }
                    if ended { onTimeout(self.stop(keep: true)) }
                }
            }
            timer = Task { [weak self] in
                while true {
                    do { try await Task.sleep(for: .seconds(1)) } catch { return }
                    guard let self, self.lifecycle.accepts(token), self.status == .listening else { return }
                    self.seconds += 1
                    if self.seconds >= Self.limit {
                        onTimeout(self.stop(keep: true))
                        return
                    }
                }
            }
        } catch {
            _ = stop(keep: false)
        }
    }

    /// Stop or invalidate a pending authorization. Late recognition callbacks
    /// cannot change or append text from a dismissed or earlier session.
    @discardableResult func stop(keep: Bool) -> String? {
        let wasListening = status == .listening
        lifecycle.cancel()
        timer?.cancel()
        timer = nil
        if engine.isRunning { engine.stop() }
        if tapInstalled {
            engine.inputNode.removeTap(onBus: 0)
            tapInstalled = false
        }
        request?.endAudio()
        task?.cancel()
        task = nil
        request = nil
        if sessionActive {
            try? AVAudioSession.sharedInstance().setActive(false, options: .notifyOthersOnDeactivation)
            sessionActive = false
        }
        if let owner = recordingOwner {
            SoundPlayer.shared.endRecording(owner: owner)
            recordingOwner = nil
        }
        let heard = transcript.trimmingCharacters(in: .whitespacesAndNewlines)
        transcript = ""
        if status != .denied { status = .idle }
        return keep && wasListening && !heard.isEmpty ? heard : nil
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
    @State private var holding = false
    @State private var pressRequest = InteractionRequest()
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.scenePhase) private var scenePhase
    @State private var startTask: Task<Void, Never>?
    private var cancelling: Bool { slide < -80 }

    var body: some View {
        Group { if available { control } }
            .task {
                let supported = await Dictation.checkAvailable()
                if !Task.isCancelled { available = supported }
            }
            .onDisappear { end(keep: false); holding = false }
            .onChange(of: scenePhase) { _, phase in
                if phase == .background { end(keep: false); holding = false }
            }
            .onReceive(NotificationCenter.default.publisher(for: AVAudioSession.interruptionNotification)) { notification in
                if notification.userInfo?[AVAudioSessionInterruptionTypeKey] as? UInt == AVAudioSession.InterruptionType.began.rawValue {
                    end(keep: false)
                }
            }
    }

    private func begin() {
        guard !pressed, let token = dictation.reserve() else { return }
        let press = pressRequest.begin()
        pressed = true
        startTask = Task {
            await dictation.start(token: token) { text in
                guard pressRequest.finish(press) else { return }
                if let text, !cancelling { onText(text) }
                pressed = false
                slide = 0
                startTask = nil
            }
            // Permission denial/unavailable audio also ends this particular press.
            if !Task.isCancelled, dictation.status != .listening, pressRequest.finish(press) {
                pressed = false
                slide = 0
                startTask = nil
            }
        }
    }

    private func end(keep: Bool) {
        pressRequest.cancel()
        startTask?.cancel()
        startTask = nil
        if let text = dictation.stop(keep: keep) { onText(text) }
        pressed = false
        slide = 0
    }

    @ViewBuilder private var control: some View {
        if available {
            VStack(alignment: .leading, spacing: Space.close) {
                HStack(spacing: Space.beside) {
                    Image(systemName: "mic.fill")
                        .font(.title3.weight(.bold))
                        .foregroundStyle(Palette.onAction)
                        .frame(width: 56, height: 56)
                        .background(cancelling ? Palette.disabledMark : Palette.action(for: path), in: Circle())
                        .scaleEffect(pressed && !reduceMotion ? 1.12 : 1)
                        .offset(x: max(slide, -100))
                        .gesture(DragGesture(minimumDistance: 0)
                            .onChanged { value in
                                if !holding {
                                    holding = true
                                    begin()
                                }
                                slide = min(0, value.translation.width)
                            }
                            .onEnded { _ in
                                end(keep: !cancelling)
                                holding = false
                            })
                        .animation(reduceMotion ? nil : Motion.snappy, value: pressed)
                        .accessibilityLabel("Dictate")
                        .accessibilityHint("Double-tap to start or stop dictating. You can also touch and hold to speak.")
                        .accessibilityAddTraits(.isButton)
                        .accessibilityAction { if pressed { end(keep: true) } else { begin() } }
                    VStack(alignment: .leading, spacing: Space.tight) {
                        if dictation.status == .listening {
                            Text(cancelling ? "Release to cancel" : "Listening · \(dictation.seconds) s of \(Dictation.limit)")
                                .typography(.label)
                                .foregroundStyle(cancelling ? Palette.inkSecondary : Palette.accent(for: path))
                            Text(dictation.transcript.isEmpty ? String(localized: "‹ Slide to cancel") : dictation.transcript)
                                .typography(.caption).foregroundStyle(Palette.inkSecondary).lineLimit(2)
                        } else if dictation.status == .requesting {
                            Text("Waiting for permission").typography(.label)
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
            .haptic(.press, trigger: pressed) { _, new in new }
        }
    }
}
