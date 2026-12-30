import SwiftUI
enum Motion {
    static let touchDown = Animation.spring(duration: 0.10, bounce: 0)
    static let release = Animation.spring(duration: 0.16, bounce: 0)
    static let snappy = Animation.spring(duration: 0.22, bounce: 0)
    static let smooth = Animation.spring(duration: 0.30, bounce: 0)
    static let camera = Animation.spring(duration: 0.60, bounce: 0)
    /// The road gliding toward you when a new step arrives (path idea 1).
    static let glide = Animation.spring(duration: 0.9, bounce: 0)
    /// Pip hopping from one trail to another. Quick at both ends, so it reads as a jump.
    static let hopDuration: Double = 0.85
    /// How long the system takes to fade from one tab to another.
    static let tabFade: Double = 0.16
    /// A tapped answer shows as chosen this long before the next question.
    static let answerPause: Double = 0.45
    /// The launch picture stays this long on a fresh start: Pip stretches once and is seen doing it.
    static let launchHold: Double = 1.2
    /// Nothing moves with Reduce Motion, so it only has to be long enough not to blink.
    static let stillLaunchHold: Double = 0.8
    /// Pip thinks this long before answering in a lesson.
    static let replyPause: Double = 0.45
    /// Between one fact about the finished climb and the next. The buttons never wait for them.
    static let factPause: Double = 0.28
    /// Pip's answer to a touch stays long enough to read, then the usual face and line return.
    static let pipAnswer: Double = 4
    /// What a stone or the flag says stays this long.
    static let trailLabel: Double = 2.5
    /// One slow breath, after something hard.
    static let breath: Double = 1.8
    static let hop = Animation.timingCurve(0.3, 0.1, 0.6, 1, duration: hopDuration)
    static let celebrate = Animation.spring(duration: 0.50, bounce: 0.15)
    /// The walked line growing to the next stop when a step is done (path draws itself).
    static let walk = Animation.spring(duration: 0.8, bounce: 0)
    /// Reduce Motion replacement for camera moves: opacity only, 0.2 s (DESIGN.md §8.4).
    static let crossFade = Animation.spring(duration: 0.20, bounce: 0)
    // The shared moments. With Reduce Motion each is the same short fade.
    /// Picking an option.
    static func choose(_ reduceMotion: Bool) -> Animation { reduceMotion ? crossFade : snappy }
    /// Moving to the next page or state.
    static func change(_ reduceMotion: Bool) -> Animation { reduceMotion ? crossFade : smooth }
    /// Something was finished.
    static func finish(_ reduceMotion: Bool) -> Animation { reduceMotion ? crossFade : celebrate }
    /// Bounded celebration artwork. Daily steps use the small local spark;
    /// full-screen confetti is a camp milestone only.
    static let sparkCount = 8
    static let summitSparkCount = 16
    static let campConfettiCount = 64
    static let campBurstDuration: Double = 2.2
    static let celebrationFrameInterval: Double = 1 / 30
    /// A transient notice stays longer at accessibility sizes; a live drag
    /// pauses the timer in the toast view.
    static let toastDuration: Double = 2.4
    static let accessibleToastDuration: Double = 6
    /// Hold-to-confirm: the fill runs linearly for the whole hold.
    static let holdDuration: Double = 1.6
    static let hold = Animation.linear(duration: holdDuration)
    /// Lighting the first spark: long enough to feel meant, short enough never to be a chore.
    static let lightDuration: Double = 0.9
    static let light = Animation.linear(duration: lightDuration)
    /// Pip's words appearing: a steady pace across the whole line, so the reading rhythm is even.
    static func reveal(_ duration: Double) -> Animation { .linear(duration: duration) }
}
