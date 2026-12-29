import SwiftUI
import UIKit

/// Going from one path's trail to another's (boards 76–78). One value says where the move is;
/// the trail reads it to hide its own Pip while Pip is in the air.
@MainActor @Observable final class TrailTravel {
    struct Trip: Identifiable {
        let id = UUID()
        let path: Path
        /// The page being left, without the tab bar. Nil: only Pip moves.
        let page: UIImage?
        /// Pip on that page, in window space.
        let start: CGRect
        /// Reduce Motion: the page fades and Pip is simply there.
        let fades: Bool
    }
    enum Stage {
        case idle
        /// The row has lit up; the page hasn't moved yet.
        case choosing(Path)
        case moving(Trip)
    }
    private(set) var stage: Stage = .idle
    /// The page has started to move, and Pip with it.
    private(set) var underWay = false
    /// The trail Pip has just arrived on, until the person leaves the Climb or starts a step.
    private(set) var greets: Path?
    /// +1 at each landing: sparks and a tap.
    private(set) var landings = 0
    /// Where Pip stands on the trail now, in window space, kept up to date by the trail.
    @ObservationIgnored var pipSpot: CGRect = .zero

    var trip: Trip? { if case .moving(let trip) = stage { trip } else { nil } }
    var isMoving: Bool { trip != nil }
    var hidesPip: Bool { trip.map { !$0.fades } ?? false }
    func isLit(_ path: Path) -> Bool { if case .choosing(let chosen) = stage { chosen == path } else { false } }

    /// Debug only: `-slowTravel 8` makes the move eight times as long, so a test can act during it.
    static var pace: Double {
        #if DEBUG
        max(1, UserDefaults.standard.double(forKey: "slowTravel"))
        #else
        1
        #endif
    }

    func choose(_ path: Path) -> Bool {
        guard case .idle = stage else { return false }
        stage = .choosing(path)
        return true
    }
    func cancel() { stage = .idle }
    func leave(for path: Path, page: UIImage?, start: CGRect, fades: Bool) {
        greets = nil
        underWay = false
        let trip = Trip(path: path, page: page, start: start, fades: fades)
        stage = .moving(trip)
        // Timed here, not in the view: switching tabs can rebuild the view and cancel its work,
        // and the picture would then stay over the trail.
        Task {
            // The tab bar cross-fades its pages. The picture holds still until that's over, so
            // the page is never seen twice.
            try? await Task.sleep(for: .seconds(Motion.tabFade))
            guard self.trip?.id == trip.id else { return }
            underWay = true
            try? await Task.sleep(for: .seconds((fades ? 0.25 : Motion.hopDuration) * Self.pace))
            land(trip.id)
        }
    }
    /// Safe to call twice: a skip and the end of the move can meet.
    func land(_ id: UUID) {
        guard let trip, trip.id == id else { return }
        stage = .idle
        greets = trip.path
        if !trip.fades { landings += 1 }
    }
    func stopGreeting() { greets = nil }
}

/// Asks before changing path (boards 134-135): where they'd be on the new one, and that nothing
/// is lost on this one.
struct PathSwitchTray: View {
    let model: AppModel
    let profile: Profile
    let path: Path
    let access: PathAccess
    let onSwitch: () -> Void
    let onStay: () -> Void
    let onPlans: () -> Void

    var body: some View {
        if access == .locked { locked } else { ask }
    }

    /// The third path, on the free plan.
    private var locked: some View {
        let free = profile.freePaths ?? []
        return VStack(spacing: Space.peer) {
            PipView(size: PipSize.medium, mood: .welcoming)
            Text("\(path.title) comes with Pro").typography(.display)
                .dynamicTypeSize(...DynamicTypeSize.accessibility2) // "Assertiveness" stays in one piece
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
                .accessibilityAddTraits(.isHeader)
            VStack(alignment: .leading, spacing: Space.beside) {
                ForEach(free, id: \.self) { item in
                    FactRow(symbol: "checkmark", path: item, title: item.title, detail: String(localized: "Free, switch any time"))
                    if item != free.last { Divider() }
                }
            }
            .padding(Inset.button)
            .background(Palette.ground, in: RoundedRectangle(cornerRadius: Metrics.cardRadius))
            VStack(spacing: Space.close) {
                Button("See plans", action: onPlans).buttonStyle(PrimaryFillStyle(path: profile.selectedPath))
                QuietButton(title: "Stay here", action: onStay)
            }
        }
        .frame(maxWidth: .infinity)
        .padding(.top, Space.beside)
    }

    /// Said before it happens, never after.
    private var note: LocalizedStringKey? {
        switch access {
        case .second: "This is your free second path. The third comes with Pro."
        case .keep: "Without Pro, two paths stay open: this one and \(profile.selectedPath.title)."
        case .open, .locked: nil
        }
    }

    private var ask: some View {
        VStack(spacing: Space.peer) {
            PipView(size: PipSize.medium)
            Text("Switch to\n\(path.title)?").typography(.display)
                .dynamicTypeSize(...DynamicTypeSize.accessibility2) // "Assertiveness" stays in one piece
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
                .accessibilityAddTraits(.isHeader)
            VStack(alignment: .leading, spacing: Space.beside) {
                FactRow(symbol: "play.fill", path: path, title: arrival.title, detail: arrival.detail)
                Divider()
                FactRow(symbol: "checkmark", path: profile.selectedPath,
                        title: String(localized: "\(profile.selectedPath.title) stays saved"), detail: profile.keptText)
            }
            .padding(Inset.button)
            .background(Palette.ground, in: RoundedRectangle(cornerRadius: Metrics.cardRadius))
            if let note {
                Text(note).typography(.label).multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
                    .accessibilityIdentifier("switch.note")
            }
            VStack(spacing: Space.close) {
                Button("Switch path", action: onSwitch)
                    .buttonStyle(PrimaryFillStyle(path: path))
                QuietButton(title: "Stay here", action: onStay)
            }
        }
        .frame(maxWidth: .infinity)
        .padding(.top, Space.beside)
    }

    private var arrival: (title: String, detail: String) {
        let done = profile.progress(for: path).completedCount
        let step = model.curriculum?.resolved(profile: profile, path: path, day: done + 1)?.title ?? ""
        return switch done {
        case 0: (String(localized: "You start at step 1"), step)
        case ..<60: (String(localized: "You carry on at step \(done + 1)"), step)
        default: (String(localized: "You reached this summit"), String(localized: "All 60 steps are done"))
        }
    }
}

extension Profile {
    /// What someone keeps on the path they're on, in plain words.
    var keptText: String {
        let done = progress(for: selectedPath).completedCount
        return switch done {
        case 0: String(localized: "You can start it any time")
        case 1: String(localized: "Your first step is kept")
        case ..<7: String(localized: "\(done) steps are kept")
        case ..<14: String(localized: "\(done) steps and Camp 1 are kept")
        default: String(localized: "\(done) steps and \(min(done / 7, 8)) camps are kept")
        }
    }
}

/// One plain fact with a symbol, before a choice that changes something.
struct FactRow: View {
    let symbol: String
    let color: Color
    let tile: Color
    let title: String
    let detail: String
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    init(symbol: String, color: Color, tile: Color, title: String, detail: String) {
        self.symbol = symbol; self.color = color; self.tile = tile; self.title = title; self.detail = detail
    }
    init(symbol: String, path: Path, title: String, detail: String) {
        self.init(symbol: symbol, color: Palette.accent(for: path), tile: Palette.tint(for: path), title: title, detail: detail)
    }

    var body: some View {
        // Large text needs the whole width, so the symbol goes above it.
        let layout = dynamicTypeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: Space.close)) : AnyLayout(HStackLayout(spacing: Space.beside))
        layout {
            Image(systemName: symbol).font(.subheadline.weight(.heavy))
                .dynamicTypeSize(...DynamicTypeSize.xxxLarge) // the symbol stays inside its tile
                .foregroundStyle(color)
                .frame(width: Metrics.iconTile, height: Metrics.iconTile)
                .background(tile, in: RoundedRectangle(cornerRadius: Metrics.iconTileRadius))
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 0) {
                Text(title).typography(.label)
                if !detail.isEmpty { Text(detail).typography(.caption).foregroundStyle(Palette.inkSecondary) }
            }
            .fixedSize(horizontal: false, vertical: true)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .accessibilityElement(children: .combine)
    }
}

/// Finds the tab's page in UIKit, to take its picture without the tab bar.
struct PagePicture: UIViewRepresentable {
    @MainActor final class Source {
        fileprivate weak var view: UIView?

        /// The page as it looks now. `pip` is painted over with the card behind it, because Pip
        /// leaves the page and flies on his own.
        func take(removing pip: CGRect) -> UIImage? {
            guard let view, let window = view.window else { return nil }
            var page: UIView?
            var next: UIResponder? = view
            while let responder = next {
                if let controller = responder as? UIViewController, let tabs = controller.tabBarController,
                   tabs.selectedViewController === controller { page = controller.view; break }
                next = responder.next
            }
            guard let page, page.bounds.width > 0 else { return nil }
            let hole = page.convert(pip.insetBy(dx: -Space.close, dy: -Space.close), from: window)
            return UIGraphicsImageRenderer(bounds: page.bounds).image { context in
                page.drawHierarchy(in: page.bounds, afterScreenUpdates: false)
                UIColor(Palette.card).resolvedColor(with: page.traitCollection).setFill()  // design-lint: ignore -- the palette colour, for UIKit drawing
                context.fill(hole)
            }
        }
    }
    let source: Source
    func makeUIView(context: Context) -> UIView {
        let view = UIView()
        view.isUserInteractionEnabled = false
        source.view = view
        return view
    }
    func updateUIView(_ view: UIView, context: Context) { source.view = view }
}

/// Over the Climb, under the tab bar: the page slides off to the right, as Climb is the first tab
/// and You the last, while Pip hops from the card to the new trail. A tap anywhere skips it.
struct TrailTravelView: View {
    let travel: TrailTravel
    let trip: TrailTravel.Trip
    @State private var page: CGFloat = 0
    @State private var hop: CGFloat = 0

    var body: some View {
        GeometryReader { geometry in
            let origin = geometry.frame(in: .global).origin
            ZStack(alignment: .topLeading) {
                if let picture = trip.page {
                    Image(uiImage: picture)
                        .resizable()
                        .frame(width: picture.size.width, height: picture.size.height)
                        .clipShape(RoundedRectangle(cornerRadius: trip.fades ? 0 : Metrics.trayRadius * min(1, page * 4)))
                        .elevation(.floating)
                        .offset(x: trip.fades ? 0 : (geometry.size.width + Space.hero) * page)
                        .opacity(trip.fades ? 1 - page : 1)
                }
                if !trip.fades {
                    HoppingPip(t: hop, start: trip.start.offsetBy(dx: -origin.x, dy: -origin.y),
                               end: landing(in: geometry.size).offsetBy(dx: -origin.x, dy: -origin.y))
                }
                Button { travel.land(trip.id) } label: {
                    Color.clear.contentShape(Rectangle())
                }
                .buttonStyle(.plain)
            }
        }
        .ignoresSafeArea()
        .accessibilityHidden(true)
        .onChange(of: travel.underWay, initial: true) { _, underWay in
            guard underWay else { return }
            let speed = 1 / TrailTravel.pace
            withAnimation((trip.fades ? Motion.crossFade : Motion.camera).speed(speed)) { page = 1 }
            if !trip.fades { withAnimation(Motion.hop.speed(speed)) { hop = 1 } }
        }
    }

    /// The trail reports the spot as soon as it's laid out; until then, today's platform on the mockup.
    private func landing(in size: CGSize) -> CGRect {
        guard travel.pipSpot == .zero else { return travel.pipSpot }
        let side = size.width * 102 / 390
        return CGRect(x: size.width * 220 / 390 - side / 2, y: size.height * 0.66 - side / 2, width: side, height: side)
    }
}

/// Pip in the air, with a tail of sparks. `t` runs from the page (0) to the trail (1).
private struct HoppingPip: View, @preconcurrency Animatable {
    var t: CGFloat
    let start: CGRect
    let end: CGRect
    var animatableData: CGFloat { get { t } set { t = newValue } }

    /// Up off the card first, then down; sideways mostly on the way down.
    private func spot(_ t: CGFloat) -> CGPoint {
        let across: CGFloat = t * t
        let up: CGFloat = 72 * sin(.pi * t)
        let x: CGFloat = start.midX + (end.midX - start.midX) * across
        let y: CGFloat = start.midY + (end.midY - start.midY) * across - up
        return CGPoint(x: x, y: y)
    }

    /// Taller in flight, squashed for the last moment on the platform.
    private var stretch: CGFloat {
        let flight: CGFloat = sin(.pi * min(1, t / 0.9))
        let landing: CGFloat = max(0, (t - 0.9) / 0.1)
        let squash: CGFloat = sin(.pi * landing)
        return 1 + 0.06 * flight - 0.10 * squash
    }
    private var tilt: Double { -10 * sin(Double.pi * Double(t)) }

    var body: some View {
        let side: CGFloat = start.width + (end.width - start.width) * t
        ZStack {
            ForEach(1..<7, id: \.self) { index in tail(index) }
            PipView(size: side, mood: .celebrating, part: .whole)
                .scaleEffect(x: 2 - stretch, y: stretch, anchor: .bottom)
                .rotationEffect(.degrees(tilt))
                .position(spot(t))
        }
    }

    @ViewBuilder private func tail(_ index: Int) -> some View {
        let back: CGFloat = t - CGFloat(index) * 0.07
        let size: CGFloat = 16 - CGFloat(index) * 1.5
        if back > 0, t < 1 {
            SparkleShape().fill(Palette.gold)
                .frame(width: size, height: size)
                .opacity(1 - Double(index) * 0.14)
                .position(spot(back))
        }
    }
}
