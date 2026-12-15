import SwiftUI

// Adapted from the adopted Kavsoft samples (Reference/Kavsoft/README.md), in BoldShift's
// tokens: SystemTray + DynamicHeightSheet + BPConcentricRectangle (tray), SheetsPort
// (floating sheets before iOS 26), DynamicIslandToast (toast), TWTextEffect (typewriter),
// CDialog (hold to confirm), BFireworks (camp fireworks) and HView + ShowcaseView (coach marks).

// MARK: - Tray: a floating sheet inset from the edges that fits its content

extension View {
    /// A compact floating tray for small decisions (DESIGN.md 10.9, SystemTray).
    func traySheet<Content: View>(isPresented: Binding<Bool>, @ViewBuilder content: @escaping () -> Content) -> some View {
        sheet(isPresented: isPresented) { TrayContainer(content: content) }
    }

    /// Full sheets float inset with rounded corners on iOS 18–25, as iOS 26 does (SheetsPort).
    @ViewBuilder func floatingSheetStyle() -> some View {
        if #available(iOS 26, *) {
            self
        } else {
            self
                .background(Palette.card, in: RoundedRectangle(cornerRadius: Metrics.trayRadius))
                .clipShape(RoundedRectangle(cornerRadius: Metrics.trayRadius))
                .padding(.horizontal, Metrics.trayInset)
                .presentationBackground(.clear)
        }
    }
}

private struct TrayContainer<Content: View>: View {
    @ViewBuilder var content: () -> Content
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    var body: some View {
        ScrollView {
            content()
                .padding(Metrics.cardPadding)
                .frame(maxWidth: .infinity, alignment: .leading)
        }
        .scrollBounceBehavior(.basedOnSize)
        .foregroundStyle(Palette.ink)
        .background(Palette.card)
        .presentationDetents(dynamicTypeSize.isAccessibilitySize ? [.large] : [.medium, .large])
        .presentationDragIndicator(.visible)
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
    @ObservationIgnored fileprivate var active = false
    func show(_ message: String) {
        guard active else { return }
        current = Toast(message: message)
        AccessibilityNotification.Announcement(message).post()
    }
    func dismiss(_ toast: Toast) { if current == toast { current = nil } }
    fileprivate func clear() { current = nil }
}

extension View {
    /// Hosts the app's one toast at the top, over the Dynamic Island and above any sheet
    /// A non-interactive pass-through window; never intercepts sheet or app touches.
    func toastHost(_ center: ToastCenter) -> some View {
        background(ToastWindowInstaller(center: center))
            .environment(center)
    }
}

private struct ToastWindowInstaller: UIViewRepresentable {
    let center: ToastCenter
    @Environment(\.scenePhase) private var scenePhase
    func makeUIView(context: Context) -> InstallerView {
        let view = InstallerView()
        view.toasts = center
        return view
    }
    func updateUIView(_ uiView: InstallerView, context: Context) {
        uiView.active = scenePhase == .active
        uiView.sync()
    }
    static func dismantleUIView(_ uiView: InstallerView, coordinator: ()) {
        uiView.detach()
    }

    final class InstallerView: UIView {
        weak var toasts: ToastCenter?
        var active = false
        override func didMoveToWindow() {
            super.didMoveToWindow()
            sync()
        }
        func detach() {
            guard let center = toasts else { return }
            center.active = false
            center.clear()
            center.window?.isHidden = true
            center.window = nil
        }
        func sync() {
            guard let center = toasts, let scene = window?.windowScene else {
                detach()
                return
            }
            center.active = active
            if !active {
                center.clear()
                center.window?.isHidden = true
                return
            }
            if center.window?.windowScene !== scene {
                center.window?.isHidden = true
                let overlay = PassThroughWindow(windowScene: scene)
                overlay.windowLevel = .statusBar + 1
                overlay.backgroundColor = .clear
                overlay.isUserInteractionEnabled = false
                let host = UIHostingController(rootView: ToastView(center: center))
                host.view.backgroundColor = .clear
                overlay.rootViewController = host
                center.window = overlay
            }
            center.window?.isHidden = false
        }
    }
}

/// A status message never owns touches, even above a sheet.
private final class PassThroughWindow: UIWindow {
    override func hitTest(_ point: CGPoint, with event: UIEvent?) -> UIView? { nil }
}

private struct ToastView: View {
    let center: ToastCenter
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    var body: some View {
        VStack {
            if let toast = center.current {
                HStack(spacing: Metrics.small) {
                    SparkleShape().fill(Palette.gold).frame(width: Metrics.labelRadius * 2, height: Metrics.labelRadius * 2)
                    Text(toast.message).typography(.label).foregroundStyle(Palette.onAction)
                        .fixedSize(horizontal: false, vertical: true)
                }
                .padding(Metrics.medium)
                .background(Palette.ink, in: RoundedRectangle(cornerRadius: Metrics.cardRadius))
                .padding(.horizontal, Metrics.pageInset)
                .padding(.top, Metrics.small)
                .transition(.opacity)
                .task(id: toast.id) {
                    do { try await Task.sleep(for: .seconds(4)) } catch { return }
                    guard !Task.isCancelled else { return }
                    center.dismiss(toast)
                }
            }
            Spacer(minLength: 0)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        .allowsHitTesting(false)
        .accessibilityHidden(true) // already announced by ToastCenter
        .animation(reduceMotion ? nil : Motion.crossFade, value: center.current)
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
            .haptic(.impact(weight: .medium), trigger: holding) { _, new in new }
            .haptic(.success, trigger: done) { _, new in new }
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

    var body: some View {
        TimelineView(.animation(paused: start == nil)) { context in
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
        .onChange(of: trigger) { _, _ in start = .now }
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
    func coachMarks(active: Bool, seen: Binding<String>) -> some View {
        overlayPreferenceValue(CoachMarkKey.self) { marks in
            GeometryReader { geometry in
                let pending = marks.values.filter { !seen.wrappedValue.split(separator: ",").contains(Substring($0.0.id)) }
                    .sorted { $0.0.order < $1.0.order }
                if active, let (mark, anchor) = pending.first {
                    CoachMarkOverlay(mark: mark, rect: geometry[anchor], size: geometry.size) {
                        seen.wrappedValue += (seen.wrappedValue.isEmpty ? "" : ",") + mark.id
                    }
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
            .fill(Palette.ink.opacity(0.6), style: FillStyle(eoFill: true))
            .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: Metrics.small) {
                Text(mark.title).typography(.cardTitle)
                Text(mark.message).typography(.body).foregroundStyle(Palette.inkSecondary)
                    .fixedSize(horizontal: false, vertical: true)
                Button("Got it", action: done)
                    .buttonStyle(PrimaryFillStyle(path: .social))
                    .padding(.top, Metrics.tight)
            }
            .padding(Metrics.cardPadding)
            .frame(width: min(size.width - Metrics.pageInset * 2, 340), alignment: .leading)
            .background(Palette.card, in: RoundedRectangle(cornerRadius: Metrics.cardRadius))
            .offset(x: Metrics.pageInset, y: below ? hole.maxY + Metrics.medium : max(Metrics.pageInset, hole.minY - 200))
            .accessibilityElement(children: .contain)
            .accessibilityAddTraits(.isModal)
        }
        .opacity(shown ? 1 : 0)
        .onAppear {
            withAnimation(reduceMotion ? Motion.crossFade : Motion.smooth) { shown = true }
            AccessibilityNotification.Announcement(mark.title).post()
        }
        .id(mark.id)
    }
}

// MARK: - Support tray

extension View {
    /// "Need more support?" (DESIGN.md 10.8): honest about what BoldShift is, in a tray.
    func supportTray(isPresented: Binding<Bool>) -> some View {
        traySheet(isPresented: isPresented) {
            VStack(alignment: .leading, spacing: Metrics.medium) {
                HStack(spacing: Metrics.medium) {
                    PipView(size: 52, glow: false, idle: false)
                    Text("Need more support?").typography(.title)
                }
                Text("BoldShift is practice for everyday conversations, not therapy or crisis support.")
                    .typography(.body).fixedSize(horizontal: false, vertical: true)
                Text("If things feel heavy, talk to someone you trust, your doctor or a local helpline. If you or someone else is in danger, call your local emergency number now.")
                    .typography(.caption).foregroundStyle(Palette.inkSecondary).fixedSize(horizontal: false, vertical: true)
                Button("Got it") { isPresented.wrappedValue = false }
                    .buttonStyle(PrimaryFillStyle(path: .social))
            }
        }
    }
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
