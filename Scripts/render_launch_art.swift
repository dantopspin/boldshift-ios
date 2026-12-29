// Draws the app icon and the launch pictures from the app's own Pip and colours. Run on a Mac:
//
//   D=BoldShift/DesignSystem; T=$(mktemp -d); cp Scripts/render_launch_art.swift $T/main.swift
//   swiftc -swift-version 6 -o $T/art $T/main.swift $D/PipArt.swift $D/PipPoses.swift $D/Palette.swift && $T/art .
import AppKit
import CoreText
import SwiftUI

func hill(_ start: CGPoint, _ add: (inout SwiftUI.Path) -> Void, in size: CGSize) -> SwiftUI.Path {
    var path = SwiftUI.Path(); path.move(to: start); add(&path)
    path.addLine(to: CGPoint(x: size.width, y: size.height)); path.addLine(to: CGPoint(x: 0, y: size.height)); path.closeSubpath()
    return path
}
func p(_ x: CGFloat, _ y: CGFloat) -> CGPoint { CGPoint(x: x, y: y) }

struct Icon: View {
    var body: some View {
        ZStack {
            LinearGradient(colors: [Palette.skyTop, Palette.skyBottom], startPoint: .top, endPoint: .bottom)
            Canvas { context, size in
                context.fill(hill(p(0, 760), { $0.addLines([p(0, 760), p(230, 610), p(512, 760), p(800, 580), p(1024, 720)]) }, in: size), with: .color(Palette.hillMid))
                context.fill(hill(p(0, 860), { $0.addLines([p(0, 860), p(512, 800), p(1024, 850)]) }, in: size), with: .color(Palette.hillSlope))
            }
            PipArt(part: .face).frame(width: 860, height: 860).offset(y: -10)
        }
        .frame(width: 1024, height: 1024)
    }
}
struct Hills: View {
    var body: some View {
        Canvas { context, size in
            context.fill(hill(p(0, 120), { $0.addLines([p(0, 120), p(70, 62), p(128, 108), p(262, 20), p(390, 112)]) }, in: size), with: .color(Palette.hillFar))
            context.fill(hill(p(0, 170), { $0.addQuadCurve(to: p(196, 150), control: p(90, 96)); $0.addQuadCurve(to: p(390, 128), control: p(302, 204)) }, in: size), with: .color(Palette.hillMid))
            context.fill(hill(p(0, 222), { $0.addQuadCurve(to: p(236, 200), control: p(120, 158)); $0.addQuadCurve(to: p(390, 186), control: p(352, 242)) }, in: size), with: .color(Palette.hillSlope))
        }
        .frame(width: 390, height: 264)
    }
}

@MainActor func save(_ view: some View, scale: CGFloat, opaque: Bool, to path: String) {
    let renderer = ImageRenderer(content: view)
    renderer.scale = scale; renderer.isOpaque = opaque
    let image = renderer.cgImage!
    let context = CGContext(data: nil, width: image.width, height: image.height, bitsPerComponent: 8, bytesPerRow: 0, space: CGColorSpace(name: CGColorSpace.sRGB)!,
                            bitmapInfo: opaque ? CGImageAlphaInfo.noneSkipLast.rawValue : CGImageAlphaInfo.premultipliedLast.rawValue)!
    context.draw(image, in: CGRect(x: 0, y: 0, width: image.width, height: image.height))
    try! NSBitmapImageRep(cgImage: context.makeImage()!).representation(using: .png, properties: [:])!.write(to: URL(fileURLWithPath: path))
}

MainActor.assumeIsolated {
    let root = CommandLine.arguments[1]
    CTFontManagerRegisterFontsForURL(URL(fileURLWithPath: root + "/BoldShift/Fonts/BricolageGrotesque.ttf") as CFURL, .process, nil)
    let assets = root + "/BoldShift/Assets.xcassets/"
    save(Icon(), scale: 1, opaque: true, to: assets + "AppIcon.appiconset/AppIcon.png")
    for scale in [2, 3] {
        func path(_ name: String) -> String { assets + "\(name).imageset/\(name)@\(scale)x.png" }
        let s = CGFloat(scale)
        save(LinearGradient(colors: [Palette.skyTop, Palette.skyBottom], startPoint: .top, endPoint: .bottom).frame(width: 8, height: 844), scale: s, opaque: true, to: path("LaunchSky"))
        save(Hills(), scale: s, opaque: false, to: path("LaunchHills"))
        save(PipArt(part: .face).frame(width: 230, height: 230), scale: s, opaque: false, to: path("LaunchPip"))
        save(Text("BoldShift").font(.custom("BricolageGrotesque-96ptExtraBold", fixedSize: 36)).tracking(-0.5).foregroundStyle(Palette.ink).frame(width: 200, height: 48),
             scale: s, opaque: false, to: path("LaunchName"))
    }
}
