import SwiftUI
import UIKit

/// The share surface receives only a count, never a profile, notes or mood.
/// The path colours the buttons here; it never reaches the image or the text.
struct CampPosterView: View {
    let completedCount: Int
    let path: Path
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @State private var rendered: UIImage?
    @State private var attempted = false

    var body: some View {
        ScrollView {
            VStack(spacing: Space.peer) {
                if let rendered {
                    Image(uiImage: rendered)
                        .resizable().scaledToFit()
                        .clipShape(RoundedRectangle(cornerRadius: Metrics.cardRadius))
                        .elevation(.floating)
                        .frame(maxHeight: Metrics.posterPreviewHeight)
                        .accessibilityLabel("BoldShift progress poster, \(completedCount) of 60 steps completed")
                } else if attempted {
                    Text("The poster could not be prepared. You can still share your progress as text.")
                        .typography(.caption)
                } else {
                    ProgressView("Preparing poster").frame(maxWidth: .infinity)
                }
                VStack(spacing: Space.tight) {
                    Text("Your progress, your choice.").typography(.title)
                        .accessibilityAddTraits(.isHeader)
                    Text("Only your step count and the BoldShift name are on it. Nothing from your journal is shared.")
                        .typography(.caption).foregroundStyle(Palette.inkSecondary)
                }
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
                if dynamicTypeSize.isAccessibilitySize { shareButtons }
            }
            .frame(maxWidth: .infinity)
            .padding(.horizontal, Inset.page)
            .padding(.vertical, Space.beside)
        }
        .safeAreaInset(edge: .bottom, spacing: 0) {
            // Pinned, except at accessibility sizes, where it would cover the page.
            if !dynamicTypeSize.isAccessibilitySize {
                shareButtons
                    .padding(.horizontal, Inset.page)
                    .padding(.vertical, Space.beside)
                    .background(Palette.ground)
            }
        }
        .navigationTitle("Progress poster")
        .navigationBarTitleDisplayMode(.inline)
        .brandPage()
        .task(id: completedCount) { render() }
    }

    private var shareButtons: some View {
        VStack(spacing: Space.beside) {
            if let rendered {
                let image = Image(uiImage: rendered)
                ShareLink(item: image, preview: SharePreview("BoldShift progress", image: image)) {
                    Label("Share poster", systemImage: "square.and.arrow.up")
                }
                .buttonStyle(PrimaryFillStyle(path: path))
            }
            ShareLink(item: "I've completed \(completedCount) of 60 practice steps in BoldShift.") {
                Label("Share as text", systemImage: "text.bubble")
            }
            .buttonStyle(SecondaryFillStyle())
        }
    }

    @MainActor private func render() {
        defer { attempted = true }
        guard (1...60).contains(completedCount) else { rendered = nil; return }
        let artwork = CampPosterArtwork(completedCount: completedCount)
            .environment(\.dynamicTypeSize, .large)
            .environment(\.colorScheme, .light)
        let renderer = ImageRenderer(content: artwork)
        renderer.proposedSize = ProposedViewSize(width: Metrics.posterWidth, height: Metrics.posterHeight)
        renderer.scale = 3
        rendered = renderer.uiImage
    }
}

/// Fixed-size export artwork, not an interactive UI (mockup 41). Preview above uses
/// accessible text and scales to the device's available width.
private struct CampPosterArtwork: View {
    let completedCount: Int
    private var camps: Int { min(completedCount / 7, 8) }
    var body: some View {
        VStack(spacing: 0) {
            Text("BoldShift").typography(.title)
            PipView(size: Metrics.posterPip, mood: .celebrating)
                .padding(.top, Space.peer)
                .padding(.bottom, Space.close)
            VStack(spacing: Space.tight) {
                (Text("\(completedCount)").font(Typography.font(.display, size: 72))
                    + Text(" of 60").font(Typography.font(.display, size: 34)).foregroundStyle(Palette.inkSecondary))
                    .monospacedDigit()
                Text("Practice steps completed").typography(.label).foregroundStyle(Palette.inkSecondary)
            }
            VStack(spacing: Space.beside) {
                GeometryReader { geometry in
                    ZStack(alignment: .leading) {
                        Capsule().fill(Palette.track)
                        Capsule().fill(Palette.gold)
                            .frame(width: geometry.size.width * CGFloat(completedCount) / 60)
                    }
                }
                .frame(height: 12)
                Text(completedCount == 60 ? "Summit reached" : camps > 0 ? "Camp \(camps) of 8" : "First steps")
                    .typography(.cardTitle).foregroundStyle(Palette.goldText)
            }
            .padding(.top, Space.peer)
            Spacer(minLength: 0)
            Text("One step at a time. At your pace.").typography(.caption).foregroundStyle(Palette.inkSecondary)
        }
        .multilineTextAlignment(.center)
        .foregroundStyle(Palette.ink)
        .padding(Space.section)
        .frame(width: Metrics.posterWidth, height: Metrics.posterHeight)
        .background { PosterScene() }
    }
}

/// Sun, ridge and the snowy rise Pip stands on.
private struct PosterScene: View {
    var body: some View {
        Canvas { context, size in
            func at(_ x: CGFloat, _ y: CGFloat) -> CGPoint { CGPoint(x: size.width * x, y: size.height * y) }
            let radius = size.width * 0.36
            let sun = at(0.5, 0.3)
            context.fill(SwiftUI.Path(ellipseIn: CGRect(x: sun.x - radius, y: sun.y - radius, width: radius * 2, height: radius * 2)),
                         with: .color(Palette.sun))
            var ridge = SwiftUI.Path()
            ridge.addLines([at(0, 0.45), at(0.22, 0.33), at(0.42, 0.42), at(0.72, 0.29), at(1, 0.44), at(1, 1), at(0, 1)])
            context.fill(ridge, with: .color(Palette.ridgeNear))
            var rise = SwiftUI.Path()
            rise.move(to: at(0, 0.495))
            rise.addQuadCurve(to: at(1, 0.495), control: at(0.5, 0.385))
            rise.addLine(to: at(1, 1)); rise.addLine(to: at(0, 1))
            context.fill(rise, with: .color(Palette.card))
        }
        .background(Palette.skyTop)
    }
}
