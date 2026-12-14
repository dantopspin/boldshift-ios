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

/// Concentric with the device corners on iOS 26 (ConcentricRectangle), a fixed radius before.
private func trayShape() -> AnyShape {
    if #available(iOS 26, *) {
        AnyShape(ConcentricRectangle(corners: .concentric(minimum: .fixed(Metrics.trayRadius)), isUniform: true))
    } else {
        AnyShape(RoundedRectangle(cornerRadius: Metrics.trayRadius))
    }
}

private struct TrayContainer<Content: View>: View {
    @ViewBuilder var content: () -> Content
    @State private var height: CGFloat = 0
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        content()
            .padding(Metrics.cardPadding + 4)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(Palette.card, in: trayShape())
            .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { height = $0 }
            .padding(.horizontal, Metrics.trayInset)
            .frame(maxHeight: .infinity, alignment: .bottom)
            .foregroundStyle(Palette.ink)
            .presentationDetents(height > 0 ? [.height(height + Metrics.trayInset)] : [.medium])
            .presentationBackground(.clear)
            .presentationDragIndicator(.hidden)
            // DynamicHeightSheet: the tray follows its content when it changes.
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
    func show(_ message: String) {
        current = Toast(message: message)
        AccessibilityNotification.Announcement(message).post()
    }
    func dismiss(_ toast: Toast) { if current == toast { current = nil } }
}

extension View {
    /// Hosts the app's one toast at the top, over the Dynamic Island (DynamicIslandToast).
    func toastHost(_ center: ToastCenter) -> some View {
        overlay(alignment: .top) { ToastView(center: center) }
            .environment(center)
    }
}

private struct ToastView: View {
    let center: ToastCenter
    @State private var drag: CGFloat = 0
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        ZStack {
            if let toast = center.current {
                HStack(spacing: Metrics.small) {
                    SparkleShape().fill(Palette.gold).frame(width: 14, height: 14)
                    Text(toast.message).typography(.label).foregroundStyle(Palette.onAction).lineLimit(1)
                }
                .padding(.horizontal, 18)
                .frame(minWidth: 126, minHeight: 38)
                .background(Palette.ink, in: Capsule())
                .offset(y: min(0, drag))
                .gesture(DragGesture().onChanged { drag = $0.translation.height }.onEnded { value in
                    if value.translation.height < -12 { center.dismiss(toast) }
                    drag = 0
                })
                .transition(reduceMotion ? .opacity : .scale(scale: 0.4, anchor: .top).combined(with: .opacity))
                .task(id: toast.id) {
                    do { try await Task.sleep(for: .seconds(2.4)) } catch { return }
                    center.dismiss(toast)
                }
                .accessibilityAddTraits(.isStaticText)
            }
        }
        .padding(.top, 11)
        .ignoresSafeArea(edges: .top)
        .animation(reduceMotion ? Motion.crossFade : Motion.celebrate, value: center.current)
    }
}

// MARK: - Typewriter text for Pip's lines

/// Pip's line appears letter by letter in about 0.6 s, once (TWTextEffect). Reduce Motion
/// shows it at once; VoiceOver always reads the whole line.
struct TypewriterText: View {
    let text: String
    var duration: Double = 0.6
    @State private var shown = 0
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        ZStack(alignment: .topLeading) {
            Text(text).hidden()
            Text(String(text.prefix(shown)))
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(text)
        .task(id: text) {
            let count = text.count
            guard !reduceMotion, count > 0 else { shown = count; return }
            shown = 0
            let step = duration / Double(count)
            for index in 1...count {
                do { try await Task.sleep(for: .seconds(step)) } catch { shown = count; return }
                shown = index
            }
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
