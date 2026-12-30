import SwiftUI
import UIKit

/// Addresses that only exist once the app is on the App Store. Everything works without them;
/// a shared picture or invitation then has no link to tap.
enum ShareLinks {
    /// The app's page on the App Store.
    static let appStore: URL? = nil
    /// The web address that opens an invitation in the app, or that page for someone without it.
    static let site: URL? = nil
}

/// What there is to show someone: a number, and one step by name if they choose to add it.
struct ShareMoment: Equatable {
    let count: Int
    /// The last step they did.
    let step: String?

    /// The first spark, a camp or the summit. Other days have nothing to announce.
    var isMilestone: Bool { count == 1 || count == 60 || (count > 0 && count % 7 == 0) }
    var title: String {
        switch count {
        case 1: String(localized: "My first brave step")
        case 60: String(localized: "I reached the summit")
        default: String(localized: "\(count) brave steps")
        }
    }
    var place: String {
        count == 60 ? String(localized: "60 brave steps")
            : count % 7 == 0 ? String(localized: "Camp \(count / 7) of 8") : String(localized: "\(count) of 60")
    }
    /// The number on the flag, where there is one.
    var flag: Int? { count == 60 ? 60 : count % 7 == 0 ? count / 7 : nil }
    var message: String {
        let words = count == 1 ? String(localized: "I did my first brave step with BoldShift. It's one small thing a day.")
            : String(localized: "\(count) brave steps so far with BoldShift. It's one small thing a day.")
        return ShareLinks.appStore.map { "\(words) \($0.absoluteString)" } ?? words
    }
}

/// Board 243: the picture, what it says, Share. It's given a count and a title, never a
/// profile, notes or feelings.
struct ShareMomentView: View {
    let moment: ShareMoment
    let path: Path
    @Environment(\.dismiss) private var dismiss
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @State private var named = false
    @State private var rendered: UIImage?
    @State private var attempted = false

    var body: some View {
        VStack(spacing: 0) {
            CloseButton { dismiss() }
                .frame(maxWidth: .infinity, alignment: .leading)
                .overlay { if !dynamicTypeSize.isAccessibilitySize { title } }
                .padding(.horizontal, Inset.page)
                .padding(.top, Space.close)
            ScrollView {
                VStack(spacing: Space.peer) {
                    if dynamicTypeSize.isAccessibilitySize { title }
                    if let rendered {
                        Image(uiImage: rendered)
                            .resizable().scaledToFit()
                            .clipShape(RoundedRectangle(cornerRadius: Metrics.cardRadius))
                            .elevation(.floating)
                            .frame(maxHeight: Metrics.posterPreviewHeight)
                            .accessibilityLabel([moment.title, moment.place, named ? moment.step : nil].compactMap(\.self).joined(separator: ". "))
                            .accessibilityIdentifier("share.picture")
                    } else if attempted {
                        Text("The picture couldn't be made. You can still share the words.").typography(.body)
                    } else {
                        ProgressView("Making the picture").frame(maxWidth: .infinity)
                    }
                    if moment.step != nil {
                        Picker("What it says", selection: $named) {
                            Text("Just the number").tag(false)
                            Text("With a step I did").tag(true)
                        }
                        .pickerStyle(.segmented)
                    }
                    Text("Your notes, feelings and photos are never on it.")
                        .typography(.label).foregroundStyle(Palette.inkSecondary)
                        .multilineTextAlignment(.center)
                        .fixedSize(horizontal: false, vertical: true)
                    if dynamicTypeSize.isAccessibilitySize { buttons }
                }
                .frame(maxWidth: .infinity)
                .padding(.horizontal, Inset.page)
                .padding(.vertical, Space.peer)
            }
            .scrollBounceBehavior(.basedOnSize)
            // Under the page, except at accessibility sizes, where it would cover it.
            if !dynamicTypeSize.isAccessibilitySize {
                buttons.padding(.horizontal, Inset.page).padding(.bottom, Space.tight)
            }
        }
        .foregroundStyle(Palette.ink)
        .background(Palette.ground.ignoresSafeArea())
        .task(id: named) { render() }
    }

    private var title: some View {
        Text("Show a friend").typography(.cardTitle).accessibilityAddTraits(.isHeader)
    }

    private var buttons: some View {
        VStack(spacing: Space.close) {
            Group {
                if let rendered {
                    let image = Image(uiImage: rendered)
                    ShareLink(item: image, message: Text(moment.message), preview: SharePreview(moment.title, image: image)) { Text("Share") }
                } else {
                    ShareLink(item: moment.message) { Text("Share") }
                }
            }
            .buttonStyle(PrimaryFillStyle(path: path))
            QuietButton(title: "Not now") { dismiss() }
        }
    }

    private func render() {
        defer { attempted = true }
        let artwork = ShareArtwork(moment: moment, step: named ? moment.step : nil)
            .environment(\.dynamicTypeSize, .large)
            .environment(\.colorScheme, .light)
        let renderer = ImageRenderer(content: artwork)
        renderer.proposedSize = ProposedViewSize(width: Metrics.posterWidth, height: Metrics.posterHeight)
        renderer.scale = 3
        rendered = renderer.uiImage
    }
}

/// The picture itself (board 242), always light and always the same size: it's an export, not a screen.
private struct ShareArtwork: View {
    let moment: ShareMoment
    let step: String?

    var body: some View {
        VStack(spacing: 0) {
            Text("BoldShift").typography(.title)
            PipView(size: Metrics.posterPip, mood: .celebrating)
                .frame(maxWidth: .infinity)
                .overlay(alignment: .bottomTrailing) { if let flag = moment.flag { pennant(flag) } }
                .padding(.top, Space.peer)
            VStack(spacing: Space.close) {
                Text(moment.title).font(Typography.font(.display, size: 44))
                Text(moment.place).typography(.cardTitle).foregroundStyle(Palette.inkSecondary)
            }
            .padding(.top, Metrics.posterGap)
            if let step {
                Text(step).typography(.cardTitle)
                    .padding(Inset.row)
                    .background(Palette.goldTint, in: RoundedRectangle(cornerRadius: Metrics.chipCardRadius))
                    .padding(.top, Space.peer)
            }
            Spacer(minLength: 0)
            Text("One small brave step a day").typography(.label).foregroundStyle(Palette.goldText)
        }
        .multilineTextAlignment(.center)
        .foregroundStyle(Palette.ink)
        .padding(Space.section)
        .frame(width: Metrics.posterWidth, height: Metrics.posterHeight)
        .background { ShareScene() }
    }

    private func pennant(_ number: Int) -> some View {
        HStack(alignment: .top, spacing: 0) {
            Capsule().fill(Palette.trailPost).frame(width: 7, height: 96)
            Text(verbatim: "\(number)").typography(.cardTitle).foregroundStyle(Palette.onGold)
                .padding(.trailing, Space.tight)
                .frame(width: 58, height: 36)
                .background(Palette.gold, in: PennantShape())
                .padding(.top, Space.tight)
        }
    }
}

/// Sun, ridge and the snowy rise Pip stands on.
private struct ShareScene: View {
    var body: some View {
        Canvas { context, size in
            func at(_ x: CGFloat, _ y: CGFloat) -> CGPoint { CGPoint(x: size.width * x, y: size.height * y) }
            let radius = size.width * 0.42
            let sun = at(0.5, 0.38)
            context.fill(SwiftUI.Path(ellipseIn: CGRect(x: sun.x - radius, y: sun.y - radius, width: radius * 2, height: radius * 2)),
                         with: .color(Palette.sun))
            var ridge = SwiftUI.Path()
            ridge.addLines([at(0, 0.56), at(0.22, 0.44), at(0.42, 0.54), at(0.72, 0.4), at(1, 0.55), at(1, 1), at(0, 1)])
            context.fill(ridge, with: .color(Palette.ridgeNear))
            var rise = SwiftUI.Path()
            rise.move(to: at(0, 0.64))
            rise.addQuadCurve(to: at(1, 0.64), control: at(0.5, 0.535))
            rise.addLine(to: at(1, 1)); rise.addLine(to: at(0, 1))
            context.fill(rise, with: .color(Palette.card))
        }
        .background(Palette.skyTop)
    }
}

/// In the corner of the pages that celebrate a camp: there when they want it, never in the way.
struct ShowFriendButton: View {
    let moment: ShareMoment
    let path: Path
    @State private var sharing = false

    var body: some View {
        TaskLink(title: "Show a friend", path: path) { sharing = true }
            .frame(maxWidth: .infinity, alignment: .trailing)
            .padding(.horizontal, Inset.page)
            .fullScreenCover(isPresented: $sharing) { ShareMomentView(moment: moment, path: path) }
    }
}
