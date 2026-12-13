//
//  TypeWriterTextView.swift
//  TWTextEffect
//
//  Created by Balaji Venkatesh on 31/08/26.
//

import SwiftUI
import CoreHaptics

/// Config
struct TypeWriterConfig {
    var font: Font = .system(size: 25, weight: .bold)
    var typingIndicatorSize: CGSize = .init(width: 20, height: 2.5)
    
    var typingDuration: Double = 0.8
    var typingPauseIntensity: PauseIntensity = .full
    
    var dismissDuration: Double = 0.4
    var dismissPauseIntensity: PauseIntensity = .none

    var textWaitDelay: Double = 1.1
    var nextContentDelay: Double = 0.4
    
    var initialDelay: Double = 0.8
    var enableTextFading: Bool = false
    
    /// Pause Intensity for each character in an animation to create typing effect
    enum PauseIntensity: CGFloat {
        case none = 0.0
        case small = 0.15
        case medium = 0.5
        case large = 0.85
        case full = 1.0
    }
}

struct TypeWriterTextView: View {
    var config: TypeWriterConfig = .init()
    var texts: [String]
    /// View properties
    @State private var startDate: Date?
    @State private var progress: CGFloat = 0
    fileprivate var hapticsManager: HapticsManager = .init()
    @Environment(\.scenePhase) private var scenePhase
    var body: some View {
        ZStack {
            if let startDate {
                /// Using Timeline to auto type each text and loop!
                let duration = config.typingDuration + config.textWaitDelay + config.dismissDuration + config.nextContentDelay
                
                TimelineView(.periodic(from: startDate, by: duration)) { ctx in
                    let index = Int((startDate.distance(to: ctx.date) / duration).rounded()) % texts.count
                    let text = texts[index]
                    
                    HStack(alignment: .bottom, spacing: 0) {
                        Text(text)
                            .font(config.font)
                            .textRenderer(TypingTextRenderer(
                                fadeEffect: config.enableTextFading,
                                progress: progress
                            ))
                            /// Positioning as same as the indicator
                            .visualEffect { [progress] content, proxy in
                                let offset = proxy.size.width
                                
                                return content
                                    .offset(x: offset * (1 - progress))
                            }
                        
                        TypingIndicator(size: config.typingIndicatorSize)
                    }
                    /// Centering Content
                    .visualEffect { [config, progress] content, proxy in
                        let offset = (proxy.size.width - config.typingIndicatorSize.width) / 2
                        
                        return content
                            .offset(x: -offset * (1 - progress))
                    }
                    .onChange(of: text, initial: true) { oldValue, newValue in
                        animateText(for: newValue)
                    }
                }
            } else {
                /// Placeholder Content
                HStack(alignment: .bottom, spacing: 0) {
                    Text(" ")
                        .font(config.font)
                        .frame(width: 0)
                    
                    TypingIndicator(size: config.typingIndicatorSize)
                }
            }
        }
        .lineLimit(1)
        .onChange(of: scenePhase, initial: true) { oldValue, newValue in
            /// Only activating engine on active phase!
            if newValue == .active {
                hapticsManager.prepareEngine()
            } else {
                hapticsManager.stopEngine()
            }
            
            Task {
                if newValue == .background {
                    startDate = nil
                } else {
                    guard startDate == nil else { return }
                    /// Initial Delay
                    try? await Task.sleep(for: .seconds(config.initialDelay))
                    startDate = .now
                }
            }
        }
    }
    
    private func animateText(for text: String) {
        Task {
            playHaptics(text: text, forDismiss: false)
            withAnimation(.typingAnimation(
                text: text,
                pause: config.typingPauseIntensity,
                duration: config.typingDuration
            )) {
                progress = 1
            }
            
            try? await Task.sleep(for: .seconds(config.typingDuration + config.textWaitDelay))
            
            playHaptics(text: text, forDismiss: true)
            withAnimation(.typingAnimation(
                text: text,
                pause: config.dismissPauseIntensity,
                duration: config.dismissDuration
            )) {
                progress = 0
            }
            
            /// Dont need to manually wait for next delay as it's already included in timeline duration!
        }
    }
    
    private func playHaptics(text: String, forDismiss: Bool) {
        guard scenePhase == .active else { return }
        
        do {
            let duration = forDismiss ? config.dismissDuration : config.typingDuration
            try hapticsManager.playHaptics(
                text: text,
                duration: duration,
                forDismiss: forDismiss
            )
        } catch {
            print(error.localizedDescription)
        }
    }
}

/// Typing Indicator
fileprivate struct TypingIndicator: View {
    var size: CGSize
    /// Customization
    var duration: CGFloat = 0.5
    var delay: CGFloat = 0.1
    var body: some View {
        Rectangle()
            .frame(width: size.width, height: size.height)
            .keyframeAnimator(initialValue: CGFloat.zero, repeating: true) { content, opacity in
                content
                    .opacity(opacity)
            } keyframes: { _ in
                MoveKeyframe(0)
                LinearKeyframe(1, duration: duration / 2)
                LinearKeyframe(1, duration: delay)
                LinearKeyframe(0, duration: duration / 2)
            }
    }
}

/// Typing Text Effect using Text Renderer
@Animatable
fileprivate struct TypingTextRenderer: TextRenderer {
    @AnimatableIgnored var fadeEffect: Bool
    var progress: CGFloat
    func draw(layout: Text.Layout, in ctx: inout GraphicsContext) {
        let slices = layout.flatMap({ $0 }).flatMap({ $0 })
        
        for (index, slice) in slices.enumerated() {
            var copy = ctx
            let rawProgress = progress * CGFloat(slices.count) - CGFloat(index)
            let progress = min(max(rawProgress, 0), 1)
            
            if fadeEffect {
                copy.opacity = progress
            } else {
                copy.opacity = progress.rounded()
            }
            
            copy.draw(slice)
        }
    }
}

/// Custom Animation for the true typing effect with pauses
fileprivate struct TypingAnimation: CustomAnimation {
    var text: String
    var pauseIntensity: TypeWriterConfig.PauseIntensity
    var duration: TimeInterval
    nonisolated func animate<V>(value: V, time: TimeInterval, context: inout AnimationContext<V>) -> V? where V : VectorArithmetic {
        let textCount = CGFloat(text.count)
        guard time <= duration else { return nil }
        
        let timeProgress = time / duration
        let index = floor(timeProgress * textCount)
        let currentProgress = (timeProgress * textCount) - index
        
        /// Each character has an individual animation value that progresses from 0 to 1.
        /// If the pause intensity is 0, each character animates smoothly for the entire duration.
        /// If the pause intensity is 0.5, each character remains paused for the first half of its animation (0 to 0.5) and animates only during the second half (0.5 to 1).
        /// If the pause intensity is 1, each character remains paused for the full duration and updates instantly at the end without animating.
        let pause = pauseIntensity.rawValue
        
        if currentProgress < pause {
            return value.scaled(by: index / textCount)
        }
        
        let newValue = (index + (currentProgress - pause) / (1 - pause)) / textCount
        return value.scaled(by: newValue)
    }
}

extension Animation {
    static func typingAnimation(text: String, pause: TypeWriterConfig.PauseIntensity, duration: TimeInterval) -> Animation {
        Animation(TypingAnimation(text: text, pauseIntensity: pause, duration: duration))
    }
}

/// Haptics Manager
@Observable
fileprivate class HapticsManager {
    var engine: CHHapticEngine?
    
    func prepareEngine() {
        #if !targetEnvironment(simulator)
        guard engine == nil else { return }
        
        do {
            engine = try CHHapticEngine()
            try engine?.start()
        } catch {
            print(error.localizedDescription)
        }
        #endif
    }
    
    func stopEngine() {
        #if !targetEnvironment(simulator)
        guard let engine else { return }
        
        Task {
            do {
                try await engine.stop()
                self.engine = nil
            } catch {
                print(error.localizedDescription)
            }
        }
        #endif
    }
    
    func playHaptics(text: String, duration: CGFloat, forDismiss: Bool) throws {
        guard let engine else { return }
        
        let indices = (0..<text.count)
        let delay = duration / CGFloat(indices.count)
        
        var events: [CHHapticEvent] = []
        
        /// This is just a simple haptics pattern, you can cutomize it according to your own needs by playing with these values!
        if forDismiss {
            events = [
                CHHapticEvent(eventType: .hapticContinuous, parameters: [
                    CHHapticEventParameter(parameterID: .hapticSharpness, value: 0.3),
                    CHHapticEventParameter(parameterID: .hapticIntensity, value: 0.2)
                ], relativeTime: 0, duration: duration)
            ]
        } else {
            events = indices.compactMap { index in
                return CHHapticEvent(eventType: .hapticTransient, parameters: [
                    CHHapticEventParameter(parameterID: .hapticSharpness, value: 0.5),
                    CHHapticEventParameter(parameterID: .hapticIntensity, value: 0.4)
                ], relativeTime: CGFloat(index) * delay)
            }
        }
        
        let pattern = try CHHapticPattern(events: events, parameters: [])
        let player = try engine.makePlayer(with: pattern)
        try player.start(atTime: CHHapticTimeImmediate)
    }
}

#Preview {
    ContentView()
}
