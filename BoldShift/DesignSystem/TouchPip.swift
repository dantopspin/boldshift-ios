import SwiftUI

/// What Pip answers when touched, by moment (DESIGN.md 42). It's only play: it never gives
/// a spark, counts anything or saves anything.
enum PipMoment: Equatable {
    case climbing, underWay, lesson, proud, calm, resting

    struct Answer: Equatable {
        let line: String
        let mood: PipView.Mood
    }

    /// Said in turn, so the same line never comes twice in a row. Words stay short: the bubble is narrow.
    var answers: [Answer] {
        switch self {
        case .climbing: [
            Answer(line: String(localized: "Hey, that tickles!"), mood: .celebrating),
            Answer(line: String(localized: "I practised today too."), mood: .determined),
            Answer(line: String(localized: "Small steps. I like those."), mood: .happy),
        ]
        case .underWay: [
            Answer(line: String(localized: "I'm right here."), mood: .happy),
            Answer(line: String(localized: "No rush at all."), mood: .determined),
        ]
        case .lesson: [
            Answer(line: String(localized: "I'm learning this too."), mood: .happy),
            Answer(line: String(localized: "Take your time."), mood: .curious),
        ]
        case .proud: [
            Answer(line: String(localized: "We did it!"), mood: .celebrating),
            Answer(line: String(localized: "High five!"), mood: .happy),
        ]
        case .calm: [
            Answer(line: String(localized: "That was a hard one."), mood: .relieved),
            Answer(line: String(localized: "Let's just breathe."), mood: .relieved),
        ]
        case .resting: [
            Answer(line: String(localized: "Mm. See you tomorrow."), mood: .resting),
            Answer(line: String(localized: "Five more minutes."), mood: .resting),
        ]
        }
    }

    /// After something hard, and asleep, Pip takes one slow breath instead of a hop.
    var hops: Bool { self != .calm && self != .resting }
}

/// Pip, answering a touch: a squash under the finger, a hop on letting go, and a short line.
/// Hidden from VoiceOver, like every Pip: there is nothing here to miss.
struct TouchPip: View {
    var size: CGFloat
    var mood: PipView.Mood = .happy
    var part = PipArt.Part.fitting
    var idle = false
    let moment: PipMoment
    /// The trail has its own bubble. Without this, Pip brings one.
    var onSay: ((String?) -> Void)?
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @State private var touches = 0
    @State private var hops = 0
    @State private var breaths = 0
    @State private var answer: PipMoment.Answer?

    var body: some View {
        Button(action: touch) {
            PipView(size: size, mood: answer?.mood ?? mood, part: part, idle: idle)
                .pipHop(trigger: hops, size: size)
                .keyframeAnimator(initialValue: CGFloat(1), trigger: breaths) { pip, breath in
                    pip.scaleEffect(breath, anchor: .bottom)
                } keyframes: { _ in
                    CubicKeyframe(1.05, duration: Motion.breath / 2)
                    CubicKeyframe(1, duration: Motion.breath / 2)
                }
        }
        .buttonStyle(PipPressStyle(size: size))
        // With Reduce Motion Pip lights up instead of moving.
        .background {
            Circle().fill(RadialGradient(colors: [Palette.pipGlow.opacity(0.7), Palette.pipGlow.opacity(0)],
                                         center: .center, startRadius: size * 0.2, endRadius: size * 0.7))
                .frame(width: size * 1.4, height: size * 1.4)
                .opacity(reduceMotion && answer != nil ? 1 : 0)
                .animation(Motion.crossFade, value: answer)
                .allowsHitTesting(false)
        }
        .overlay(alignment: .topLeading) {
            if onSay == nil, let answer, !dynamicTypeSize.isAccessibilitySize {
                PipSays(text: answer.line)
                    .frame(width: PipSays.width)
                    // Beside the head, which is narrower than the box, so the bubble stays on the screen.
                    .visualEffect { [size] bubble, _ in bubble.offset(x: size * 0.86) }
                    .allowsHitTesting(false)
                    .transition(.opacity)
            }
        }
        .accessibilityHidden(true)
        .task(id: touches) {
            guard answer != nil else { return }
            do { try await Task.sleep(for: .seconds(Motion.pipAnswer)) } catch { return }
            settle()
        }
        .onChange(of: moment) { _, _ in settle() }
    }

    private func touch() {
        let answers = moment.answers
        let next = answers[touches % answers.count]
        touches += 1
        withAnimation(Motion.crossFade) { answer = next }
        onSay?(next.line)
        guard !reduceMotion else { return }
        if moment.hops { hops += 1 } else { breaths += 1 }
    }

    private func settle() {
        withAnimation(Motion.crossFade) { answer = nil }
        onSay?(nil)
    }
}

/// Pip gives under the finger, more than a button does. Only Pip takes the touch, not the empty
/// corners of its box, which can lie over a label, or what's under its feet.
private struct PipPressStyle: ButtonStyle {
    let size: CGFloat
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    func makeBody(configuration: Configuration) -> some View {
        let pressed = configuration.isPressed
        configuration.label
            .contentShape(Rectangle().size(width: size * 0.8, height: size * 0.66).offset(x: size * 0.1, y: size * 0.2))
            .animation(reduceMotion ? nil : pressed ? Motion.touchDown : Motion.release) { pip in
                pip.scaleEffect(x: pressed && !reduceMotion ? 1.12 : 1, y: pressed && !reduceMotion ? 0.86 : 1, anchor: .bottom)
            }
            .haptic(.press, trigger: pressed) { _, down in down }
    }
}

/// Pip's speech bubble, with its small tail on the left.
struct PipSays: View {
    static let width: CGFloat = 100
    let text: String
    var body: some View {
        TypewriterText(text: text)
            .typography(.caption)
            .foregroundStyle(Palette.ink)
            .fixedSize(horizontal: false, vertical: true)
            .padding(.horizontal, Inset.chip).padding(.vertical, Space.close)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(Palette.card, in: RoundedRectangle(cornerRadius: Metrics.chipCardRadius))
            .overlay(alignment: .topLeading) {
                Rectangle().fill(Palette.card).frame(width: 12, height: 12)
                    .rotationEffect(.degrees(45)).offset(x: -5, y: 22)
            }
            .elevation(.raised)
            .dynamicTypeSize(.large)
            .accessibilityHidden(true)
    }
}

private struct Hop {
    var lift: CGFloat = 0
    var stretch: CGFloat = 1
}

extension View {
    /// Pip's one hop: a squash, a jump, a settle. For a finished step and for a touch.
    func pipHop(trigger: Int, size: CGFloat) -> some View {
        keyframeAnimator(initialValue: Hop(), trigger: trigger) { pip, hop in
            pip.scaleEffect(x: hop.stretch, y: 2 - hop.stretch, anchor: .bottom)
                .offset(y: hop.lift * size * 0.456)
        } keyframes: { _ in
            KeyframeTrack(\.lift) {
                SpringKeyframe(0, duration: 0.12)
                SpringKeyframe(-0.55, duration: 0.28)
                SpringKeyframe(0, duration: 0.26)
            }
            KeyframeTrack(\.stretch) {
                SpringKeyframe(1.12, duration: 0.12)
                SpringKeyframe(0.94, duration: 0.28)
                SpringKeyframe(1.08, duration: 0.10)
                SpringKeyframe(1, duration: 0.20)
            }
        }
    }
}
