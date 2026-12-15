import SwiftUI
import Observation
import LocalAuthentication

@MainActor @Observable
final class PrivacyLock {
    private static let key = "privacy.deviceAuthenticationEnabled"
    private(set) var session = PrivacySession(enabled: UserDefaults.standard.bool(forKey: PrivacyLock.key))
    private(set) var error: String?
    @ObservationIgnored private var context: LAContext?

    var enabled: Bool { session.enabled }
    var authenticating: Bool {
        if case .authenticating = session.phase { return true }
        return false
    }

    func authenticate(_ intent: PrivacySession.Intent) async {
        guard let token = session.begin(intent) else { return }
        error = nil
        let auth = LAContext()
        context = auth
        var reason: NSError?
        guard auth.canEvaluatePolicy(.deviceOwnerAuthentication, error: &reason) else {
            if session.resolve(token: token, success: false) {
                error = String(localized: "Set up a device passcode or biometrics in Settings to use app lock.")
            }
            context = nil
            return
        }
        // LAContext stays on the main actor; the callback transfers only Bool.
        let success: Bool = await withCheckedContinuation { continuation in
            auth.evaluatePolicy(.deviceOwnerAuthentication, localizedReason: "Protect your private BoldShift progress.") { success, _ in
                continuation.resume(returning: success)
            }
        }
        let accepted = success && !Task.isCancelled
        guard session.resolve(token: token, success: accepted) else { return }
        context = nil
        UserDefaults.standard.set(session.enabled, forKey: Self.key)
        if !accepted { error = String(localized: "Authentication did not complete. You can try again.") }
    }

    /// Only after confirmed successful local erasure.
    func resetAfterErase() {
        context?.invalidate()
        context = nil
        session = PrivacySession(enabled: false)
        UserDefaults.standard.removeObject(forKey: Self.key)
        error = nil
    }

    func background() {
        session.background()
        context?.invalidate()
        context = nil
        error = nil
    }
}

struct PrivacyGate: View {
    let model: AppModel
    @Environment(\.scenePhase) private var scenePhase
    @State private var privacy = PrivacyLock()

    var body: some View {
        Group {
            if privacy.enabled && !privacy.session.allowsContent {
                cover
            } else {
                // Keep local drafts and navigation alive during a transient
                // inactive phase. Actual backgrounding still locks the session.
                RootView(model: model)
                    .opacity(privacy.enabled && scenePhase != .active ? 0 : 1)
                    .accessibilityHidden(privacy.enabled && scenePhase != .active)
                    .allowsHitTesting(!privacy.enabled || scenePhase == .active)
                    .overlay {
                        if privacy.enabled && scenePhase != .active { cover }
                    }
            }
        }
        .environment(privacy)
        .background(PrivacyShieldInstaller(visible: privacy.enabled && scenePhase != .active))
        .onChange(of: scenePhase) { _, phase in
            if phase == .background { privacy.background() }
        }
    }

    private var cover: some View {
        VStack(spacing: Metrics.large) {
            Image(systemName: "lock.shield")
                .typography(.display)
                .accessibilityHidden(true)
            Text("BoldShift").typography(.display)
            if scenePhase == .active {
                Text("Your progress is private.").typography(.body)
                PrimaryButton(title: privacy.authenticating ? String(localized: "Authenticating") : String(localized: "Unlock"), path: .social) {
                    Task { await privacy.authenticate(.unlock) }
                }
                .disabled(privacy.authenticating)
                if let error = privacy.error {
                    Text(error).typography(.caption).multilineTextAlignment(.center)
                }
            }
        }
        .padding(Metrics.pageInset)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .foregroundStyle(Palette.ink)
        .background(Palette.ground.ignoresSafeArea())
    }
}

struct PrivacySettings: View {
    @Environment(PrivacyLock.self) private var privacy
    private var lockTitle: String {
        let context = LAContext()
        _ = context.canEvaluatePolicy(.deviceOwnerAuthenticationWithBiometrics, error: nil)
        switch context.biometryType {
        case .faceID: return String(localized: "Lock with Face ID")
        case .touchID: return String(localized: "Lock with Touch ID")
        default: return String(localized: "Lock with passcode")
        }
    }

    var body: some View {
        Section {
            // Mockup 6: a lock tile and a switch; changing it still asks for authentication first.
            Toggle(isOn: Binding(get: { privacy.enabled }, set: { on in
                guard on != privacy.enabled else { return }
                Task { await privacy.authenticate(on ? .enable : .disable) }
            })) {
                RowLabel(kind: .lock, path: .social, title: LocalizedStringKey(lockTitle))
            }
            .disabled(privacy.authenticating)
            Text(privacy.enabled
                 ? "App lock is on. Use Face ID, Touch ID or your device passcode when returning to BoldShift."
                 : "Require device authentication when opening BoldShift or returning from the background.")
                .typography(.caption)
                .foregroundStyle(Palette.inkSecondary)
            if let error = privacy.error {
                Text(error).typography(.caption)
            }
        } header: { Eyebrow("Privacy") }
    }
}


/// App-owned scene shield above our sheets and toast window while inactive.
/// It does not become key or participate in authentication. Actual system
/// snapshot behavior must still be verified on physical devices.
private struct PrivacyShieldInstaller: UIViewRepresentable {
    let visible: Bool
    func makeUIView(context: Context) -> ShieldAnchor { ShieldAnchor() }
    func updateUIView(_ uiView: ShieldAnchor, context: Context) {
        uiView.visible = visible
        uiView.sync()
    }
    static func dismantleUIView(_ uiView: ShieldAnchor, coordinator: ()) {
        uiView.removeShield()
    }

    final class ShieldAnchor: UIView {
        var visible = false
        private var shield: UIWindow?
        override func didMoveToWindow() {
            super.didMoveToWindow()
            sync()
        }
        func removeShield() {
            shield?.isHidden = true
            shield = nil
        }
        func sync() {
            guard visible, let scene = window?.windowScene else {
                removeShield()
                return
            }
            if shield?.windowScene !== scene {
                removeShield()
                let cover = UIWindow(windowScene: scene)
                cover.windowLevel = .alert + 2
                let controller = UIViewController()
                controller.view.backgroundColor = UIColor(Palette.ground)
                controller.view.accessibilityElementsHidden = true
                cover.rootViewController = controller
                shield = cover
            }
            shield?.isHidden = false
        }
    }
}
