import SwiftUI
import Observation
import LocalAuthentication
import UIKit

@MainActor @Observable
final class PrivacyLock {
    private static let key = "privacy.deviceAuthenticationEnabled"
    static var persistedEnabled: Bool { UserDefaults.standard.bool(forKey: key) }
    private(set) var session = PrivacySession(enabled: PrivacyLock.persistedEnabled)
    private(set) var error: String?
    @ObservationIgnored private var context: LAContext?
    @ObservationIgnored private var asked = false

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

    /// Asks by itself once each time the app is opened. After a cancel it waits for the button.
    func unlockOnce() async {
        guard !asked, enabled, !session.allowsContent else { return }
        asked = true
        await authenticate(.unlock)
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
        asked = false
        context?.invalidate()
        context = nil
        error = nil
    }
}

struct PrivacyGate: View {
    let model: AppModel
    @Environment(\.scenePhase) private var scenePhase
    @State private var privacy = PrivacyLock()
    @State private var curtain = PrivacyCurtain()
    /// The app is first built after the first unlock. Later locks cover it instead of closing
    /// it, so a half-written note or a chosen photo is still there afterwards.
    @State private var opened = false

    private var active: Bool { scenePhase == .active }
    private var covered: Bool { privacy.enabled && (!active || !privacy.session.allowsContent) }

    var body: some View {
        Group {
            if opened || privacy.session.allowsContent {
                RootView(model: model)
                    .opacity(covered ? 0 : 1)
                    .accessibilityHidden(covered)
                    .allowsHitTesting(!covered)
                    .overlay { if covered { PrivacyCover(active: active) } }
            } else {
                PrivacyCover(active: active)
            }
        }
        .environment(privacy)
        .onChange(of: privacy.session.allowsContent, initial: true) { _, allowed in if allowed { opened = true } }
        // A reminder that names a step goes when app lock comes on.
        .onChange(of: privacy.enabled) { _, _ in Task { await model.renewReminders() } }
        .onChange(of: privacy.enabled, initial: true) { _, enabled in
            if enabled {
                model.disableWidgetProgress()
                Task { await model.stepActivity.reconcile(keeping: nil) }
            }
        }
        .onChange(of: scenePhase) { _, phase in
            if phase == .background { privacy.background() }
        }
        // Sheets and full-screen pages sit above this view, so the cover has its own window.
        .onChange(of: [covered, active, privacy.session.allowsContent], initial: true) { _, _ in
            curtain.update(shown: covered, locked: !privacy.session.allowsContent) {
                PrivacyCover(active: active).environment(privacy)
            }
        }
    }
}

/// The lock's own window, above every sheet, page and alert of the app.
@MainActor
private final class PrivacyCurtain {
    private var window: UIWindow?

    func update<Cover: View>(shown: Bool, locked: Bool, @ViewBuilder cover: () -> Cover) {
        guard shown else {
            window?.isHidden = true
            window = nil
            hideOthers(false)
            return
        }
        // The keyboard has a window of its own, higher than this one.
        if locked { UIApplication.shared.sendAction(#selector(UIResponder.resignFirstResponder), to: nil, from: nil, for: nil) }
        let content = AnyView(cover())
        if let host = window?.rootViewController as? UIHostingController<AnyView> {
            host.rootView = content
        } else if let scene = UIApplication.shared.connectedScenes.compactMap({ $0 as? UIWindowScene }).first {
            let new = UIWindow(windowScene: scene)
            new.windowLevel = .alert + 1
            new.overrideUserInterfaceStyle = .light
            new.rootViewController = UIHostingController(rootView: content)
            new.isHidden = false
            window = new
        }
        hideOthers(window != nil)
    }

    /// VoiceOver must not read a page the lock is covering.
    private func hideOthers(_ hidden: Bool) {
        for scene in UIApplication.shared.connectedScenes.compactMap({ $0 as? UIWindowScene }) {
            for other in scene.windows where other !== window { other.accessibilityElementsHidden = hidden }
        }
    }
}

private struct PrivacyCover: View {
    let active: Bool
    @Environment(PrivacyLock.self) private var privacy

    var body: some View {
        VStack(spacing: Space.peer) {
            Image(systemName: "lock.shield")
                .typography(.display)
                .accessibilityHidden(true)
            Text("BoldShift").typography(.display)
            if active {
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
        .padding(Inset.page)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .foregroundStyle(Palette.ink)
        .background(Palette.ground.ignoresSafeArea())
        .onChange(of: active, initial: true) { _, active in
            // Its own task: Face ID makes the app inactive for a moment, which mustn't cancel it.
            if active { Task { await privacy.unlockOnce() } }
        }
    }
}

struct PrivacySettings: View {
    let path: Path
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
            .tint(Palette.action(for: path))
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
