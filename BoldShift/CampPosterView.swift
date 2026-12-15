import SwiftUI
import UIKit

/// The share surface receives only a count, never a profile, path, notes or mood.
struct CampPosterView: View {
    let completedCount: Int
    @State private var rendered: UIImage?

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: Metrics.large) {
                Text("Your progress, your choice.").typography(.title)
                Text("This image includes only your completed step count and the BoldShift wordmark. Nothing from your journal is shared.")
                    .typography(.body)
                if let rendered {
                    let image = Image(uiImage: rendered)
                    image.resizable().scaledToFit()
                        .clipShape(RoundedRectangle(cornerRadius: Metrics.cardRadius))
                        .accessibilityLabel("BoldShift progress poster, \(completedCount) of 60 steps completed")
                    ShareLink(item: image, preview: SharePreview("BoldShift progress", image: image)) {
                        Label("Share poster", systemImage: "square.and.arrow.up")
                            .frame(minHeight: Metrics.minTapTarget)
                    }
                } else {
                    Text("The poster could not be prepared. You can still share your progress as text.")
                        .typography(.caption)
                }
                ShareLink(item: "I've completed \(completedCount) of 60 practice steps in BoldShift.") {
                    Label("Share as text", systemImage: "text.bubble")
                        .frame(minHeight: Metrics.minTapTarget)
                }
            }
            .padding(Metrics.pageInset)
        }
        .navigationTitle("Progress poster")
        .brandPage()
        .task(id: completedCount) { render() }
    }

    @MainActor private func render() {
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

/// Fixed-size export artwork, not an interactive UI. Preview above uses
/// accessible text and scales to the device's available width.
private struct CampPosterArtwork: View {
    let completedCount: Int
    private var camps: Int { min(completedCount / 7, 8) }
    var body: some View {
        VStack(spacing: Metrics.large) {
            Text("BoldShift").typography(.title)
            Spacer()
            BrandGlyph(kind: completedCount == 60 ? .summit : .spark, size: Metrics.posterGlyph)
            Text(completedCount == 60 ? "Summit reached" : camps > 0 ? "Camp \(camps) of 8" : "First steps")
                .typography(.title)
            Text("\(completedCount) / 60").typography(.display)
                .monospacedDigit()
            Text("Practice steps completed").typography(.body)
            CampBar(done: completedCount, path: .social)
                .tint(Palette.goldText)
                .padding(.horizontal, Metrics.large)
            Spacer()
            Text("One step at a time. At your pace.").typography(.caption)
        }
        .multilineTextAlignment(.center)
        .foregroundStyle(Palette.ink)
        .padding(Metrics.large)
        .frame(width: Metrics.posterWidth, height: Metrics.posterHeight)
        .background(Palette.ground)
    }
}
