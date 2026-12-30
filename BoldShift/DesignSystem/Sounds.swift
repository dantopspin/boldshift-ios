import AVFoundation
import SwiftUI

// Four quiet sounds for the moments that matter (the Subsonic idea, without the dependency).
// They are synthesised here as short WAVs, so there are no audio files to license or ship.
// The ambient session follows the silent switch and mixes with whatever is already playing.
// You › Preferences › Sounds turns them off.

extension EnvironmentValues {
    @Entry var soundsEnabled = true
}

enum SoundCue: CaseIterable, Sendable {
    /// A soft wooden tick when choosing an option.
    case choose
    /// Two rising notes when committing to a step.
    case commit
    /// A warm bell when a step is done.
    case spark
    /// A rising four-note shimmer when a camp is reached.
    case camp
}

@MainActor
final class SoundPlayer {
    static let shared = SoundPlayer()
    private var players: [SoundCue: AVAudioPlayer] = [:]
    private var gate = AudioCueGate()
    private var preparing = false

    /// One shared audio session. An active recording owns it; stop any cue
    /// before changing the category so it cannot be heard in the microphone.
    func beginRecording(owner: UUID) -> Bool {
        guard gate.beginRecording(owner: owner) else { return false }
        for player in players.values { player.stop() }
        return true
    }

    func endRecording(owner: UUID) {
        gate.endRecording(owner: owner)
    }

    /// Generate the existing short cues off the main actor. The first instant
    /// interaction may be silent; never queue a cue to play after the moment.
    func prepare() async {
        guard players.isEmpty, !preparing else { return }
        preparing = true
        defer { preparing = false }
        let waves = await Task.detached(priority: .utility) {
            Dictionary(uniqueKeysWithValues: SoundCue.allCases.map { ($0, Self.wav(for: $0)) })
        }.value
        // Only the bounded cue cache is installed even if the preference toggled
        // during preparation; no cue is played by preparation.
        for (cue, data) in waves {
            if let player = try? AVAudioPlayer(data: data) { players[cue] = player }
        }
    }

    func play(_ cue: SoundCue) {
        guard gate.allowsCue, let player = players[cue] else { return }
        let session = AVAudioSession.sharedInstance()
        // Dictation and interruptions can change the category. Check the real
        // session on each cue rather than trusting a process-lifetime flag.
        do {
            if session.category != .ambient || session.mode != .default {
                try session.setCategory(.ambient, mode: .default)
            }
            player.currentTime = 0
            player.play()
        } catch {
            // A cue is optional; never interfere with an unavailable session.
        }
    }

    // MARK: Synthesis

    nonisolated private static let rate = 44_100.0

    /// A note: frequency, start time, gain, decay time constant, and overtones (ratio, level).
    private struct Note: Sendable {
        let frequency: Double
        let start: Double
        var gain = 1.0
        var decay = 0.3
        var overtones: [(Double, Double)] = [(2, 0.25), (3, 0.08)]
    }

    nonisolated private static func notes(for cue: SoundCue) -> (length: Double, peak: Double, notes: [Note]) {
        let bell: [(Double, Double)] = [(2.76, 0.35), (5.4, 0.12)]
        switch cue {
        case .choose:
            return (0.06, 0.22, [Note(frequency: 1400, start: 0, decay: 0.008, overtones: [(2.1, 0.3)])])
        case .commit:
            return (0.7, 0.3, [Note(frequency: 392, start: 0, decay: 0.22),
                               Note(frequency: 523.25, start: 0.09, decay: 0.28)])
        case .spark:
            return (1.4, 0.26, [Note(frequency: 1046.5, start: 0, decay: 0.45, overtones: bell),
                                Note(frequency: 1568, start: 0.07, gain: 0.6, decay: 0.4, overtones: bell)])
        case .camp:
            let steps = [523.25, 659.25, 783.99, 1046.5]
            return (2.0, 0.24, steps.enumerated().map { index, frequency in
                Note(frequency: frequency, start: Double(index) * 0.09, gain: index == 3 ? 1 : 0.75,
                     decay: index == 3 ? 0.6 : 0.35, overtones: bell)
            })
        }
    }

    nonisolated static func wav(for cue: SoundCue) -> Data {
        let (length, peak, notes) = notes(for: cue)
        let count = Int(length * rate)
        var samples = [Double](repeating: 0, count: count)
        for note in notes {
            let first = Int(note.start * rate)
            guard first < count else { continue }
            for index in first..<count {
                let t = Double(index - first) / rate
                let attack = min(1, t / 0.004)
                let envelope = attack * exp(-t / note.decay) * note.gain
                var value = sin(2 * .pi * note.frequency * t)
                for (ratio, level) in note.overtones {
                    value += level * sin(2 * .pi * note.frequency * ratio * t) * exp(-t / (note.decay * 0.6))
                }
                samples[index] += value * envelope
            }
        }
        // Normalise to the cue's peak, with a short fade so the end never clicks.
        let loudest = samples.map(abs).max() ?? 1
        let fade = Int(0.02 * rate)
        var data = Data()
        func append<T: FixedWidthInteger>(_ value: T) { withUnsafeBytes(of: value.littleEndian) { data.append(contentsOf: $0) } }
        data.append(contentsOf: Array("RIFF".utf8)); append(UInt32(36 + count * 2))
        data.append(contentsOf: Array("WAVEfmt ".utf8)); append(UInt32(16)); append(UInt16(1)); append(UInt16(1))
        append(UInt32(rate)); append(UInt32(rate * 2)); append(UInt16(2)); append(UInt16(16))
        data.append(contentsOf: Array("data".utf8)); append(UInt32(count * 2))
        for (index, sample) in samples.enumerated() {
            let tail = min(1, Double(count - index) / Double(fade))
            let value = sample / max(loudest, 0.0001) * peak * tail
            append(Int16(max(-1, min(1, value)) * Double(Int16.max)))
        }
        return data
    }
}

private struct SoundModifier<Trigger: Equatable>: ViewModifier {
    @Environment(\.soundsEnabled) private var enabled
    @Environment(\.scenePhase) private var scenePhase
    let cue: SoundCue
    let trigger: Trigger
    let condition: (Trigger, Trigger) -> Bool
    func body(content: Content) -> some View {
        content.onChange(of: trigger) { old, new in
            if enabled && scenePhase == .active && condition(old, new) { SoundPlayer.shared.play(cue) }
        }
    }
}

extension View {
    /// Plays a cue when the trigger changes, like `.haptic`, unless sounds are off.
    func sound<Trigger: Equatable>(_ cue: SoundCue, trigger: Trigger,
                                   condition: @escaping (Trigger, Trigger) -> Bool = { _, _ in true }) -> some View {
        modifier(SoundModifier(cue: cue, trigger: trigger, condition: condition))
    }
}
