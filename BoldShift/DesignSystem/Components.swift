import SwiftUI

// Adapted from the adopted Kavsoft samples (Reference/Kavsoft/README.md), in BoldShift's
// tokens: SystemTray + DynamicHeightSheet (tray, now native sheet geometry),
// DynamicIslandToast (toast), TWTextEffect (typewriter),
// CDialog (hold to confirm), BFireworks (camp fireworks) and HView + ShowcaseView (coach marks).

// MARK: - Shared patterns (DESIGN.md §5.4)

/// How far a surface sits above the page.
enum Elevation {
    /// Cards on the page.
    case rest
    /// Round buttons, labels in the scene, prints.
    case raised
    /// Things over other content: the step bar, a feedback sheet, the poster.
    case floating
}

extension View {
    @ViewBuilder func elevation(_ level: Elevation) -> some View {
        switch level {
        case .rest: shadow(color: Palette.shade.opacity(0.05), radius: 12, y: 8)
        case .raised: shadow(color: Palette.shade.opacity(0.10), radius: 6, y: 4)
        case .floating: shadow(color: Palette.shade.opacity(0.14), radius: 16, y: 6)
        }
    }

    /// The card surface: white by day, and with a thin edge at night.
    func cardSurface(_ level: Elevation = .rest) -> some View {
        background {
            RoundedRectangle(cornerRadius: Metrics.cardRadius).fill(Palette.card)
                .strokeBorder(Palette.cardEdge, lineWidth: Stroke.hairline).elevation(level)
        }
    }

    /// Fill and outline of one option among several: path tint and a 2 pt line when chosen.
    func choiceSurface(_ selected: Bool, path: Path, radius: CGFloat = Metrics.chipCardRadius) -> some View {
        background(selected ? Palette.tint(for: path) : Palette.card, in: RoundedRectangle(cornerRadius: radius))
            .overlay(RoundedRectangle(cornerRadius: radius)
                .strokeBorder(selected ? Palette.fill(for: path) : Palette.hairline, lineWidth: selected ? Stroke.selected : Stroke.outline))
    }

    /// The same for a chip in a row: solid path colour when chosen.
    func chipSurface(_ selected: Bool, path: Path) -> some View {
        foregroundStyle(selected ? Palette.onAction : Palette.ink)
            .background(selected ? Palette.action(for: path) : Palette.card, in: Capsule())
            .overlay(Capsule().strokeBorder(selected ? Color.clear : Palette.hairline, lineWidth: Stroke.outline))
    }
}

/// The one way out of a full-screen page or a sheet: 44 pt, white, raised.
/// `overPhoto` is the dark version, only for a control on top of a picture.
struct CloseButton: View {
    var label: LocalizedStringKey = "Close"
    var overPhoto = false
    let action: () -> Void
    var body: some View {
        Button(action: action) {
            Image(systemName: "xmark").font(.footnote.weight(.heavy))
                .foregroundStyle(overPhoto ? Palette.onAction : Palette.inkSecondary)
                .dynamicTypeSize(...DynamicTypeSize.xxxLarge) // the symbol stays inside its circle
                .frame(width: Metrics.minTapTarget, height: Metrics.minTapTarget)
                .background { Circle().fill(overPhoto ? Palette.shade.opacity(0.6) : Palette.card).elevation(.raised) }
                .contentShape(Circle())
        }
        .buttonStyle(PressableButtonStyle())
        .accessibilityLabel(label)
    }
}

/// Back to the page before, in a flow of questions. Its arrow lines up with the page's edge.
struct BackButton: View {
    let action: () -> Void
    var body: some View {
        Button(action: action) {
            Image(systemName: "chevron.left")
                .font(.body.weight(.bold))
                .dynamicTypeSize(...DynamicTypeSize.xxxLarge) // the arrow stays inside its button
                .frame(width: Metrics.minTapTarget, height: Metrics.minTapTarget)
                .contentShape(Rectangle())
        }
        .buttonStyle(PressableButtonStyle())
        .padding(.leading, -Space.beside)
        .accessibilityLabel("Back")
    }
}

// MARK: - Tray: a native sheet that fits its content

extension View {
    /// A compact native decision sheet, with a full-height scrolling fallback.
    func traySheet<Content: View>(isPresented: Binding<Bool>, @ViewBuilder content: @escaping () -> Content) -> some View {
        sheet(isPresented: isPresented) { TrayContainer(content: content) }
    }
    /// The same for a page with more than one: an enum means two can never be up at once.
    func traySheet<Item: Identifiable, Content: View>(item: Binding<Item?>, onDismiss: (() -> Void)? = nil,
                                                      @ViewBuilder content: @escaping (Item) -> Content) -> some View {
        sheet(item: item, onDismiss: onDismiss) { value in TrayContainer { content(value) } }
    }

    /// Use the OS sheet surface and corner geometry, not a second floating card
    /// or lookups into UIKit's private sheet view hierarchy.
    @ViewBuilder func floatingSheetStyle() -> some View {
        if #available(iOS 26, *) {
            self
        } else {
            self
                .presentationBackground(Palette.card)
                .presentationCornerRadius(Metrics.trayRadius)
        }
    }
}

struct TrayContainer<Content: View>: View {
    @ViewBuilder var content: () -> Content
    @State private var height: CGFloat = 0
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    private var detent: PresentationDetent {
        if dynamicTypeSize.isAccessibilitySize { return .large }
        return height > 0 ? .height(height) : .medium
    }

    var body: some View {
        ScrollView {
            content()
                .padding(Inset.card)
                .frame(maxWidth: .infinity, alignment: .leading)
                .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { height = $0 }
        }
        // A page's own margins would otherwise reach the sheets it opens.
        .contentMargins(.all, 0, for: .scrollContent)
        .scrollBounceBehavior(.basedOnSize)
        .foregroundStyle(Palette.ink)
        .presentationDetents([detent])
        .presentationBackground(Palette.card)
        .presentationDragIndicator(dynamicTypeSize.isAccessibilitySize ? .visible : .automatic)
        .floatingSheetStyle()
        .animation(reduceMotion ? nil : Motion.smooth, value: height)
    }
}

// MARK: - Toast that grows out of the Dynamic Island

struct Toast: Identifiable, Equatable {
    let id = UUID()
    let message: String
}

@MainActor @Observable final class ToastCenter {
    private(set) var current: Toast?
    /// The toast lives in its own pass-through window so it shows above sheets too.
    @ObservationIgnored fileprivate var window: UIWindow?
    func show(_ message: String) {
        current = Toast(message: message)
        AccessibilityNotification.Announcement(message).post()
    }
    func dismiss(_ toast: Toast) { if current == toast { current = nil } }
}

extension View {
    /// Hosts the app's one toast at the top, over the Dynamic Island and above any sheet
    /// (DynamicIslandToast: a pass-through window that only takes touches on the toast).
    func toastHost(_ center: ToastCenter) -> some View {
        background(ToastWindowInstaller(center: center))
            .environment(center)
    }
}

private struct ToastWindowInstaller: UIViewRepresentable {
    let center: ToastCenter
    func makeUIView(context: Context) -> UIView {
        let view = InstallerView()
        view.toasts = center
        return view
    }
    func updateUIView(_ uiView: UIView, context: Context) {}

    final class InstallerView: UIView {
        weak var toasts: ToastCenter?
        override func didMoveToWindow() {
            super.didMoveToWindow()
            guard let center = toasts, center.window == nil, let scene = window?.windowScene else { return }
            let overlay = PassThroughWindow(windowScene: scene)
            overlay.windowLevel = .statusBar + 1
            overlay.backgroundColor = .clear
            let host = UIHostingController(rootView: ToastView(center: center))
            host.view.backgroundColor = .clear
            overlay.rootViewController = host
            overlay.isHidden = false
            center.window = overlay
        }
    }
}

/// Touches go through everywhere except on the toast itself.
private final class PassThroughWindow: UIWindow {
    override func hitTest(_ point: CGPoint, with event: UIEvent?) -> UIView? {
        guard let hit = super.hitTest(point, with: event), let root = rootViewController?.view else { return nil }
        if #available(iOS 26, *) {
            return root.layer.hitTest(point)?.name == nil ? root : nil
        }
        for subview in root.subviews.reversed() {
            if subview.hitTest(subview.convert(point, from: root), with: event) != nil { return hit }
        }
        return nil
    }
}

private struct ToastView: View {
    let center: ToastCenter
    @GestureState private var drag: CGFloat? = nil
    private struct Lifetime: Equatable {
        let id: UUID
        let dragging: Bool
    }
    /// Wider than the gap between the clock and the status icons: the toast moves below the
    /// status bar instead of sitting at the Dynamic Island, where the icons would draw over it.
    @State private var wide = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    var body: some View {
        let expanded = wide || dynamicTypeSize.isAccessibilitySize
        GeometryReader { proxy in
            ZStack {
                if let toast = center.current {
                    HStack(spacing: Space.close) {
                        SparkleShape().fill(Palette.gold).frame(width: 14, height: 14)
                            .accessibilityHidden(true)
                        Text(toast.message).typography(.label).foregroundStyle(Palette.onAction)
                            .lineLimit(dynamicTypeSize.isAccessibilitySize ? nil : expanded ? 2 : 1)
                            .fixedSize(horizontal: !expanded, vertical: expanded)
                    }
                    .padding(.horizontal, Inset.button)
                    .padding(.vertical, expanded ? Space.beside : 0)
                    .frame(minWidth: 126, minHeight: 38)
                    .frame(maxWidth: expanded ? proxy.size.width - 2 * Inset.page : nil)
                    .background(Palette.panel, in: Capsule())
                    .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { width in
                        if !wide && width > 180 { wide = true }
                    }
                    .offset(y: min(0, drag ?? 0))
                    .gesture(DragGesture(coordinateSpace: .global)
                        .updating($drag) { value, state, transaction in
                            transaction.animation = nil
                            state = value.translation.height
                        }
                        .onEnded { value in
                            // A notification dismissal changes no saved data. A deliberate
                            // fast flick can dismiss it, unlike slide-to-start.
                            let moved = -value.translation.height
                            let projected = -value.predictedEndTranslation.height
                            if moved >= Metrics.toastDismissDistance ||
                                (moved >= Metrics.toastDragStart && projected >= Metrics.toastFlickDistance) {
                                center.dismiss(toast)
                            }
                        })
                    .animation(reduceMotion || drag != nil ? nil : Motion.snappy, value: drag)
                    .transition(reduceMotion ? .opacity : .scale(scale: 0.4, anchor: .top).combined(with: .opacity))
                    .task(id: Lifetime(id: toast.id, dragging: drag != nil)) {
                        // Do not expire the notice under the user's finger. Restart the
                        // short timeout on release or system gesture cancellation.
                        guard drag == nil else { return }
                        do { try await Task.sleep(for: .seconds(dynamicTypeSize.isAccessibilitySize ? Motion.accessibleToastDuration : Motion.toastDuration)) } catch { return }
                        guard !Task.isCancelled else { return }
                        center.dismiss(toast)
                    }
                    .onChange(of: toast.id) { _, _ in wide = false }
                    .accessibilityAddTraits(.isStaticText)
                    .accessibilityAction(named: Text("Dismiss notification")) { center.dismiss(toast) }
                }
            }
            .padding(.top, expanded ? proxy.safeAreaInsets.top + 4 : 11)  // design-lint: ignore -- the toast grows out of the Dynamic Island, a fixed hardware position
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
            .ignoresSafeArea()
            .animation(Motion.change(reduceMotion), value: center.current)
        }
    }
}

// MARK: - Typewriter text for Pip's lines

/// Pip's line appears letter by letter in about 0.6 s, once (TWTextEffect). Reduce Motion
/// shows it at once; VoiceOver always reads the whole line.
struct TypewriterText: View {
    let text: String
    var duration: Double = 0.6
    @State private var progress: Double = 0
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        // Apple's TextRenderer (WWDC24): each letter fades and settles in place instead of
        // popping in, and the layout is final from the first frame, so lines never re-wrap.
        Text(text)
            .textRenderer(GlyphReveal(progress: progress))
            .accessibilityLabel(text)
            .task(id: text) {
                guard !reduceMotion, !text.isEmpty else { progress = 1; return }
                progress = 0
                withAnimation(Motion.reveal(duration)) { progress = 1 }
            }
    }
}

/// Reveals glyphs in reading order as `progress` goes from 0 to 1: each fades in over a short
/// overlap and rises 2 pt into place.
private struct GlyphReveal: TextRenderer, Animatable {
    var progress: Double
    var animatableData: Double {
        get { progress }
        set { progress = newValue }
    }

    func draw(layout: Text.Layout, in context: inout GraphicsContext) {
        let glyphs = layout.flatMap { line in line.flatMap { run in run.map { $0 } } }
        let count = Double(max(glyphs.count, 1))
        // How many glyphs fade at once; the rest are either fully drawn or not yet.
        let overlap = 4.0
        for (index, glyph) in glyphs.enumerated() {
            let amount = min(1, max(0, (progress * (count + overlap) - Double(index)) / overlap))
            guard amount > 0 else { continue }
            var copy = context
            copy.opacity = amount
            copy.translateBy(x: 0, y: (1 - amount) * 2)
            copy.draw(glyph)
        }
    }
}

// MARK: - Hold to confirm

/// Destructive actions need a 1.6 s hold, with a fill that shows progress (CDialog).
/// VoiceOver users confirm with a double tap and a second explicit action.
struct HoldToConfirmButton: View {
    let title: LocalizedStringKey
    let action: () -> Void
    @State private var holding = false
    @State private var done = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        Text(title)
            .typography(.button)
            .foregroundStyle(Palette.onAction)
            .frame(maxWidth: .infinity, minHeight: Metrics.primaryHeight)
            .background {
                GeometryReader { geometry in
                    ZStack(alignment: .leading) {
                        Palette.destructive.opacity(0.55)
                        Palette.destructive.frame(width: holding || done ? geometry.size.width : 0)
                    }
                }
            }
            .clipShape(RoundedRectangle(cornerRadius: Metrics.buttonRadius))
            .scaleEffect(holding && !reduceMotion ? Metrics.pressedScale : 1)
            .onLongPressGesture(minimumDuration: Motion.holdDuration) {
                done = true
                action()
            } onPressingChanged: { pressing in
                withAnimation(pressing ? Motion.hold : Motion.release) { holding = pressing }
            }
            .haptic(.commit, trigger: holding) { _, new in new }
            .haptic(.finish, trigger: done) { _, new in new }
            .accessibilityElement()
            .accessibilityLabel(title)
            .accessibilityAddTraits(.isButton)
            .accessibilityHint("Touch and hold to confirm")
            .accessibilityAction { done = true; action() }
    }
}

// MARK: - Camp fireworks

/// Three short bursts in the path colour and gold, once, when a camp is reached (BFireworks,
/// one-shot, normal blending so it shows on the light sky). Never shown under Reduce Motion.
struct CampFireworks: View {
    let path: Path
    let trigger: Int
    @State private var start: Date?
    private let duration = 2.2
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        TimelineView(.animation(minimumInterval: Motion.celebrationFrameInterval, paused: start == nil || scenePhase != .active || reduceMotion)) { context in
            Canvas { canvas, size in
                guard let start else { return }
                let elapsed = context.date.timeIntervalSince(start)
                let bursts: [(CGFloat, CGFloat, Double)] = [(0.30, 0.30, 0), (0.70, 0.24, 0.35), (0.52, 0.40, 0.7)]
                let colors = [Palette.fill(for: path), Palette.gold, Palette.pipGlow]
                for (index, burst) in bursts.enumerated() {
                    let t = elapsed - burst.2
                    guard t > 0, t < 1.3 else { continue }
                    let center = CGPoint(x: size.width * burst.0, y: size.height * burst.1)
                    let progress = t / 1.3
                    for particle in 0..<22 {
                        let angle = Double(particle) / 22 * 2 * .pi + Double(index)
                        let speed = (particle.isMultiple(of: 2) ? 120.0 : 85.0)
                        let distance = speed * (1 - pow(1 - progress, 3))
                        let fall = 40 * progress * progress
                        let point = CGPoint(x: center.x + cos(angle) * distance, y: center.y + sin(angle) * distance + fall)
                        let radius = 3.2 * (1 - progress) + 0.8
                        canvas.fill(SwiftUI.Path(ellipseIn: CGRect(x: point.x - radius, y: point.y - radius,
                                                                  width: radius * 2, height: radius * 2)),
                                    with: .color(colors[(particle + index) % colors.count].opacity(1 - progress)))
                    }
                }
            }
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
        .onChange(of: trigger) { _, _ in
            if scenePhase == .active && !reduceMotion && !ProcessInfo.processInfo.isLowPowerModeEnabled { start = .now }
        }
        .onChange(of: scenePhase) { _, phase in if phase != .active { start = nil } }
        .onChange(of: reduceMotion) { _, reduced in if reduced { start = nil } }
        .task(id: start) {
            guard start != nil else { return }
            do { try await Task.sleep(for: .seconds(duration)) } catch { return }
            start = nil
        }
    }
}

// MARK: - Coach marks

/// One-time tips with a spotlight on a real control (HView's card, ShowcaseView's anchors).
struct CoachMark: Equatable {
    let id: String
    let order: Int
    let title: String
    let message: String
    static func == (a: Self, b: Self) -> Bool { a.id == b.id }
}

struct CoachMarkKey: PreferenceKey {
    static let defaultValue: [String: (CoachMark, Anchor<CGRect>)] = [:]
    static func reduce(value: inout [String: (CoachMark, Anchor<CGRect>)], nextValue: () -> [String: (CoachMark, Anchor<CGRect>)]) {
        value.merge(nextValue()) { $1 }
    }
}

extension View {
    func coachMark(_ mark: CoachMark) -> some View {
        anchorPreference(key: CoachMarkKey.self, value: .bounds) { [mark.id: (mark, $0)] }
    }

    /// Shows the marks not yet seen, in order, one at a time. `seen` stores their ids.
    func coachMarks(active: Bool, seen: Binding<String>, onVisibilityChange: @escaping (Bool) -> Void = { _ in }) -> some View {
        overlayPreferenceValue(CoachMarkKey.self) { marks in
            GeometryReader { geometry in
                let pending = marks.values.filter { !seen.wrappedValue.split(separator: ",").contains(Substring($0.0.id)) }
                    .sorted { $0.0.order < $1.0.order }
                if active, let (mark, anchor) = pending.first {
                    CoachMarkOverlay(mark: mark, rect: geometry[anchor], size: geometry.size) {
                        seen.wrappedValue += (seen.wrappedValue.isEmpty ? "" : ",") + mark.id
                    }
                    .onAppear { onVisibilityChange(true) }
                    .onDisappear { onVisibilityChange(false) }
                }
            }
        }
    }
}

private struct CoachMarkOverlay: View {
    let mark: CoachMark
    let rect: CGRect
    let size: CGSize
    let done: () -> Void
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var shown = false

    var body: some View {
        let hole = rect.insetBy(dx: -8, dy: -8)
        let below = hole.maxY + 180 < size.height
        ZStack(alignment: .topLeading) {
            SwiftUI.Path { shape in
                shape.addRect(CGRect(origin: CGPoint(x: -100, y: -200), size: CGSize(width: size.width + 200, height: size.height + 400)))
                shape.addRoundedRect(in: hole, cornerSize: CGSize(width: Metrics.chipCardRadius, height: Metrics.chipCardRadius))
            }
            .fill(Palette.shade.opacity(0.6), style: FillStyle(eoFill: true))
            .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: Space.close) {
                Text(mark.title).typography(.cardTitle)
                Text(mark.message).typography(.body).foregroundStyle(Palette.inkSecondary)
                    .fixedSize(horizontal: false, vertical: true)
                Button("Got it", action: done)
                    .buttonStyle(PrimaryFillStyle(path: .social))
                    .padding(.top, Space.tight)
            }
            .padding(Inset.card)
            .frame(width: min(size.width - Inset.page * 2, 340), alignment: .leading)
            .cardSurface()
            .offset(x: Inset.page, y: below ? hole.maxY + Space.beside : max(Inset.page, hole.minY - 200))
            .accessibilityElement(children: .contain)
            .accessibilityAddTraits(.isModal)
        }
        .opacity(shown ? 1 : 0)
        .onAppear {
            withAnimation(Motion.change(reduceMotion)) { shown = true }
            AccessibilityNotification.Announcement(mark.title).post()
        }
        .id(mark.id)
    }
}

// MARK: - Support tray

extension View {
    /// "Need more support?" (DESIGN.md 10.8): honest about what BoldShift is, in a tray.
    func supportTray(isPresented: Binding<Bool>) -> some View {
        traySheet(isPresented: isPresented) { SupportTray { isPresented.wrappedValue = false } }
    }
}

struct SupportTray: View {
    let onClose: () -> Void
    var body: some View {
        VStack(alignment: .leading, spacing: Space.beside) {
            HStack(spacing: Space.beside) {
                PipView(size: PipSize.small, idle: false)
                Text("Need more support?").typography(.title)
            }
            Text("BoldShift is practice for everyday conversations, not therapy or crisis support.")
                .typography(.body).fixedSize(horizontal: false, vertical: true)
            Text("If things feel heavy, talk to someone you trust, your doctor or a local helpline. If you or someone else is in danger, call your local emergency number now.")
                .typography(.caption).foregroundStyle(Palette.inkSecondary).fixedSize(horizontal: false, vertical: true)
            Button("Got it", action: onClose)
                .buttonStyle(PrimaryFillStyle(path: .social))
        }
    }
}

// MARK: - Status bar

/// Everything below the top safe area; the other edges stay open for bars and shadows. Scrolled
/// content fades out over the last points instead of being cut. At rest nothing fades, so a
/// title at the top is always crisp.
private struct BelowStatusBar: ViewModifier {
    /// 0 at rest, 1 once the page has scrolled the height of the fade.
    @State private var strength: CGFloat = 0
    private static let reach: CGFloat = 400

    func body(content: Content) -> some View {
        content
            .onScrollGeometryChange(for: CGFloat.self) { scroll in
                min(1, max(0, (scroll.contentOffset.y + scroll.contentInsets.top) / Metrics.topFade))
            } action: { strength = $1 }
            .mask {
                VStack(spacing: 0) {
                    LinearGradient(colors: [.black.opacity(1 - strength), .black],  // design-lint: ignore -- a mask's alpha, never seen as a colour
                                   startPoint: .top, endPoint: .bottom)
                        .frame(height: Metrics.topFade)
                    Rectangle()
                }
                .padding(.horizontal, -Self.reach)
                .padding(.bottom, -Self.reach)
            }
    }
}

extension View {
    /// Keeps scrolled text from running under the clock on pages without a navigation bar.
    /// A mask rather than a cover, so VoiceOver has no extra element to land on.
    func clippedBelowStatusBar() -> some View { modifier(BelowStatusBar()) }
}

/// "1 completed step", "4 completed steps".
func completedSteps(_ count: Int) -> String {
    count == 1 ? String(localized: "1 completed step") : String(localized: "\(count) completed steps")
}

// MARK: - Brand pages

extension View {
    /// Pushed pages and forms on the brand ground instead of system grey.
    func brandPage() -> some View {
        scrollContentBackground(.hidden)
            .background(Palette.ground.ignoresSafeArea())
            .foregroundStyle(Palette.ink)
    }
}

enum BrandAppearance {
    /// Navigation titles in Bricolage, like every in-app title.
    @MainActor static func apply() {
        _ = Typography.font(.display, size: 34)
        let navigation = UINavigationBar.appearance()
        if let large = UIFont(name: "BricolageGrotesque-96ptExtraBold", size: 34),
           let inline = UIFont(name: "BricolageGrotesque-96ptExtraBold", size: 18) {
            navigation.largeTitleTextAttributes = [.font: UIFontMetrics(forTextStyle: .largeTitle).scaledFont(for: large)]
            navigation.titleTextAttributes = [.font: UIFontMetrics(forTextStyle: .headline).scaledFont(for: inline)]
        }
    }
}
