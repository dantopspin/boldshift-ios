//
//  Fireworks.swift
//  BFireworks
//
//  Created by Balaji Venkatesh on 27/10/26.
//

import SwiftUI

struct Fireworks: View {
    /// Customization Properties
    var colors: [Color]
    var burstCount = 8
    var sparksPerBurst = 250
    var sparkSize = 0.65
    /// 1: Half view height
    var burstSize = 0.5
    var rocketDuration = 1.0
    var burstDuration = 2.0
    
    var body: some View {
        TimelineView(.animation) { timeline in
            let time = timeline.date.timeIntervalSinceReferenceDate
            
            Canvas { ctx, size in
                ctx.blendMode = .plusLighter
                
                for index in 0..<burstCount {
                    /// Drawing Firework
                    drawFirework(
                        index: index,
                        time: time,
                        ctx: &ctx,
                        size: size
                    )
                }
            }
        }
    }
    
    private func drawFirework(
        index: Int,
        time: TimeInterval,
        ctx: inout GraphicsContext,
        size: CGSize
    ) {
        /// Modify the value, if you need any pauses!
        let pause: CGFloat = CGFloat(index) * 0
        let cycleLength = rocketDuration + burstDuration + pause
        let cycle = time / cycleLength + CGFloat(index) * 0.37
        let elapsed = (cycle - floor(cycle)) * cycleLength
        let randomBase = CGFloat(index) * 100 + floor(cycle)
        
        /// Colors
        let colorCount = CGFloat(colors.count)
        let primaryColor = colors[Int(random(randomBase + 1) * colorCount)]
        let secondaryColor = colors[Int(random(randomBase + 2) * colorCount)]
        
        let location: CGPoint = .init(
            x: random(randomBase + 3) * size.width,
            y: (0.1 + 0.8 * random(randomBase + 4)) * size.height
        )
        
        if elapsed < rocketDuration {
            let startLocation = CGPoint(
                x: location.x + (random(randomBase + 5) - 0.5) * size.width * 0.3,
                y: size.height
            )
            
            /// Drawing Rocket
            drawRocket(
                from: startLocation,
                to: location,
                progress: elapsed / rocketDuration,
                color: primaryColor,
                ctx: &ctx
            )
        } else if elapsed < rocketDuration + burstDuration {
            /// Drawing Bursts
            drawBursts(
                center: location,
                progress: (elapsed - rocketDuration) / burstDuration,
                primaryColor: primaryColor,
                secondaryColor: secondaryColor,
                randomBase: randomBase,
                time: time,
                context: &ctx,
                size: size
            )
        }
    }
    
    private func drawRocket(
        from: CGPoint,
        to: CGPoint,
        progress: CGFloat,
        color: Color,
        ctx: inout GraphicsContext
    ) {
        let head = rocketPosition(at: progress, start: from, end: to)
        let tail = rocketPosition(at: max(0, progress - 0.3), start: from, end: to)
        
        /// Tail Shape
        let tailShape = Path { path in
            path.move(to: tail)
            path.addLine(to: head)
        }
        
        ctx.stroke(
            tailShape,
            with: .linearGradient(Gradient(colors: [.clear, color]), startPoint: tail, endPoint: head),
            lineWidth: sparkSize * 0.9
        )
        
        /// Head Circle
        ctx.fill(circle(at: head, radius: sparkSize * 0.6), with: .color(.white))
    }
    
    private func drawBursts(
        center: CGPoint,
        progress: Double,
        primaryColor: Color,
        secondaryColor: Color,
        randomBase: Double,
        time: Double,
        context: inout GraphicsContext,
        size: CGSize
    ) {
        /// Customize these properties, according to your needs!
        let radiusRandom = (0.4 + 0.3 * random(randomBase + 6)) * (1 - pow(1 - progress, 4))
        let radius = size.height * burstSize * radiusRandom
        let fade = 1 - progress
        let drop = progress * progress * size.height * 0.07
        
        /// Center Flash
        if progress < 0.15 {
            let flashRadius = size.height * 0.35 * burstSize
            context.fill(
                circle(at: center, radius: flashRadius),
                with: .radialGradient(Gradient(
                    colors: [.white.opacity(1 - progress / 0.15), .clear]),
                    center: center, startRadius: 0, endRadius: flashRadius
                )
            )
        }
        
        /// Sparks
        for index in 0..<sparksPerBurst {
            /// Customize these properties, according to your needs!
            let value = random(randomBase + Double(index) * 7.1)
            let angle = random(randomBase + Double(index) * 3.3) * 2 * .pi
            //let distance = radius * pow(value, 0.3)
            let distance = radius * pow(value, 0.53)
            let twinkle = 0.4 + 0.6 * abs(sin(time * (6 + 12 * value) + value * 40))
            
            let point = CGPoint(
                x: center.x + cos(angle) * distance,
                y: center.y + sin(angle) * distance + drop
            )
            
            let sparkColor = index % 3 == 0 ? secondaryColor : primaryColor
            context.fill(
                circle(at: point, radius: sparkSize),
                with: .color(sparkColor.opacity(fade * twinkle))
            )
        }
    }
    
    private func circle(at center: CGPoint, radius: Double) -> Path {
        Path(ellipseIn: CGRect(
            x: center.x - radius,
            y: center.y - radius,
            width: radius * 2,
            height: radius * 2
        ))
    }
    
    private func rocketPosition(at t: Double, start: CGPoint, end: CGPoint) -> CGPoint {
        /// Update the animation according to your needs!
        let eased = UnitCurve.easeOut.value(at: t)
        return CGPoint(
            x: start.x + (end.x - start.x) * eased,
            y: start.y + (end.y - start.y) * eased
        )
    }
    
    private func random(_ base: CGFloat) -> CGFloat {
        let value = sin(base * 12.9898) * 43758.5453
        return value - floor(value)
    }
}

#Preview {
    ContentView()
}
