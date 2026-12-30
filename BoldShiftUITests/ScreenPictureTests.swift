import UIKit
import XCTest

/// Key screens against reviewed pictures, so an accidental change in layout or colour is noticed.
/// It adds to the audits and flows and replaces none of them. Plain XCTest: no package.
@MainActor
final class ScreenPictureTests: XCTestCase {
    nonisolated private static let width = 201
    /// More than this share of the pixels differing means the screen changed. Two runs of the same build stay
    /// under a tenth of it.
    private static let allowed = 0.01

    private struct Screen {
        let name: String, seed: String
        var arguments: [String] = []
        var dark = false
        /// The part of the screen compared, from the top. Dates further down change every day.
        var height = 1.0
        var open: (XCUIApplication) -> XCUIElement
    }

    private static let largest = ["-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityXXXL"]
    private static let screens: [Screen] = [
        Screen(name: "step", seed: "ready") { tap($0, "Start"); return $0.buttons["Slide to start"] },
        Screen(name: "step-dark", seed: "ready", dark: true) { tap($0, "Start"); return $0.buttons["Slide to start"] },
        Screen(name: "step-largest-text", seed: "ready", arguments: largest) { tap($0, "Start"); return $0.buttons["Start step"] },
        Screen(name: "lesson", seed: "ready") { tap($0, "Start"); tap($0, "start.lesson"); return $0.buttons["Try it with Pip"] },
        Screen(name: "practice", seed: "ready", arguments: ["-tab", "practice"], height: 0.85) { $0.buttons["Practise with Pip"] },
        Screen(name: "rehearsal", seed: "ready", arguments: ["-tab", "practice"]) { tap($0, "Practise with Pip"); return $0.buttons["See how it might land"] },
        Screen(name: "growth", seed: "growthRecap", arguments: ["-tab", "growth"], height: 0.6) { $0.buttons["All skills"] },
        Screen(name: "again", seed: "again", arguments: ["-tab", "practice"]) { tap($0, "event.steps"); return $0.staticTexts["These steps come with Pro"] }
    ]

    private static func tap(_ app: XCUIApplication, _ id: String) {
        let button = app.buttons[id]
        XCTAssertTrue(button.waitForExistence(timeout: 10), id)
        button.tap()
    }

    func testKeyScreensMatchTheirPictures() throws {
        let records = ProcessInfo.processInfo.environment["RECORD_SCREENS"] == "1"
        let screen = try XCTUnwrap(XCUIScreen.main.screenshot().image.cgImage), version = ProcessInfo.processInfo.operatingSystemVersion
        let folder = "\(version.majorVersion)-\(version.minorVersion)-\(screen.width)x\(screen.height)"
        let pictures = Bundle(for: Self.self).url(forResource: "ScreenPictures", withExtension: nil)?.appendingPathComponent(folder)
        let documented = "26-2-1178x2556"
        if !records {
            let present = pictures.map { FileManager.default.fileExists(atPath: $0.path) } == true
            if folder == documented {
                XCTAssertTrue(present, "Missing required reviewed pictures for \(folder)")
                guard present else { return }
            } else if !present {
                throw XCTSkip("No reviewed pictures for \(folder); run the documented simulator snapshot gate separately.")
            }
        }
        if records {
            let place = XCTAttachment(string: folder)
            place.name = "folder-\(folder)"
            place.lifetime = .keepAlways
            add(place)
        }
        var taken: [String: Pixels] = [:]
        for screen in Self.screens {
            let app = XCUIApplication()
            app.launchArguments = ["-seed", screen.seed, "-freeTier", "-AppleLanguages", "(en)", "-AppleLocale", "en_US"] + screen.arguments
            XCUIDevice.shared.appearance = screen.dark ? .dark : .light
            app.launch()
            XCTAssertTrue(screen.open(app).waitForExistence(timeout: 10), screen.name)
            RunLoop.current.run(until: .now + 1.5) // the page has arrived and its words are typed out
            var now = try XCTUnwrap(Pixels(app.screenshot().image, height: screen.height))
            // A slow simulator can take a while to go dark, or miss the first request.
            for _ in 0..<5 where screen.dark && !now.isDark {
                XCUIDevice.shared.appearance = .light
                XCUIDevice.shared.appearance = .dark
                RunLoop.current.run(until: .now + 2)
                now = try XCTUnwrap(Pixels(app.screenshot().image, height: screen.height))
            }
            app.terminate()
            taken[screen.name] = now
            attach(now, name: records ? "record-\(screen.name)" : "\(screen.name)-now")
            guard !records else { continue }
            let file = try XCTUnwrap(pictures).appendingPathComponent("\(screen.name).png")
            let reviewed = try XCTUnwrap(UIImage(contentsOfFile: file.path).flatMap { Pixels($0, height: 1) }, "No picture for \(screen.name)")
            // Prove the same decoded reference used by the comparison detects a deliberately changed image.
            // This guards against a comparator that silently returns zero, without modifying a golden file.
            XCTAssertGreaterThan(reviewed.difference(from: reviewed.deliberatelyChanged()), Self.allowed,
                                 "\(screen.name): changed reference was not detected")
            XCTAssertEqual(reviewed.difference(from: reviewed), 0)
            let share = now.difference(from: reviewed)
            print("PICTURE \(screen.name) \(share)")
            XCTAssertLessThanOrEqual(share, Self.allowed, "\(screen.name) changed")
        }
        XCUIDevice.shared.appearance = .light
        // The comparison itself has to notice a real difference.
        let day = try XCTUnwrap(taken["step"]), night = try XCTUnwrap(taken["step-dark"]), other = try XCTUnwrap(taken["lesson"])
        XCTAssertGreaterThan(day.difference(from: night), 10 * Self.allowed)
        XCTAssertGreaterThan(day.difference(from: other), Self.allowed)
    }

    private func attach(_ pixels: Pixels, name: String) {
        guard let image = pixels.image else { return }
        let attachment = XCTAttachment(image: image)
        attachment.name = name
        attachment.lifetime = .keepAlways
        add(attachment)
    }

    /// A small copy without the status bar and Home indicator, which aren't ours.
    private struct Pixels {
        let width: Int, height: Int
        var bytes: [UInt8]

        init?(_ source: UIImage, height share: Double) {
            guard let picture = source.cgImage else { return nil }
            let isReviewed = picture.width == ScreenPictureTests.width
            let scale = Double(ScreenPictureTests.width) / Double(picture.width)
            let full = Double(picture.height) * scale
            let top = isReviewed ? 0 : (full * 0.07).rounded(), bottom = isReviewed ? full : (full * 0.96 * share).rounded()
            width = ScreenPictureTests.width
            height = Int(bottom - top)
            bytes = [UInt8](repeating: 255, count: width * height * 4)
            let (width, height) = (width, height)
            let drawn = bytes.withUnsafeMutableBytes { buffer -> Bool in
                guard let context = CGContext(data: buffer.baseAddress, width: width, height: height, bitsPerComponent: 8, bytesPerRow: width * 4,
                                              space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue) else { return false }
                context.interpolationQuality = isReviewed ? .none : .high
                context.draw(picture, in: CGRect(x: 0, y: Double(height) + top - full, width: Double(width), height: full))
                return true
            }
            guard drawn else { return nil }
        }

        var image: UIImage? {
            var copy = bytes
            return copy.withUnsafeMutableBytes { buffer in
                CGContext(data: buffer.baseAddress, width: width, height: height, bitsPerComponent: 8, bytesPerRow: width * 4,
                          space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue)?.makeImage().map(UIImage.init(cgImage:))
            }
        }

        /// Change at least 2% of the pixels by far more than the comparison's colour tolerance.
        func deliberatelyChanged() -> Pixels {
            var result = self
            let count = (width * height + 49) / 50
            for index in 0..<count {
                let offset = index * 4
                result.bytes[offset] = bytes[offset] < 128 ? 255 : 0
            }
            return result
        }

        /// Judged by the bottom row, which is the page's own background.
        var isDark: Bool { bytes.suffix(width * 4).enumerated().allSatisfy { $0.offset % 4 == 3 || $0.element < 128 } }

        /// The share of pixels that look different; antialiasing doesn't count.
        func difference(from other: Pixels) -> Double {
            guard width == other.width, height == other.height else { return 1 }
            var changed = 0
            for index in stride(from: 0, to: bytes.count, by: 4)
            where (0..<3).contains(where: { abs(Int(bytes[index + $0]) - Int(other.bytes[index + $0])) > 24 }) { changed += 1 }
            return Double(changed) / Double(width * height)
        }
    }
}
