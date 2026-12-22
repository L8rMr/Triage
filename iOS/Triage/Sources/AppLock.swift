import SwiftUI
import LocalAuthentication

/// Settings › General › Lock Triage: Face ID, Touch ID, or the passcode before this phone can be used to look at or
/// control a computer. Its own window above everything, so sheets, the PDF editor, and the remote screen are covered too.
/// The connection underneath stays up; only what's on screen is locked.
@MainActor final class AppLock: ObservableObject {
    static let shared = AppLock()
    static let key = "app.lock"
    /// Switching apps for a moment doesn't ask again.
    static let grace: TimeInterval = 60

    @Published private(set) var locked = false
    @Published private(set) var note: String?
    private var window: UIWindow?
    private var left: Date?
    private var asking = false

    var on: Bool { UserDefaults.standard.bool(forKey: Self.key) }

    /// Should coming back after `away` seconds ask again? (nil: a fresh launch)
    nonisolated static func shouldLock(on: Bool, away: TimeInterval?) -> Bool {
        guard on else { return false }
        guard let away else { return true }
        return away < 0 || away >= grace       // a clock set back counts as a long time
    }

    /// What this phone unlocks with, or nil when it has no passcode at all (then there's nothing to lock with).
    static var method: String? {
        let c = LAContext()
        guard c.canEvaluatePolicy(.deviceOwnerAuthentication, error: nil) else { return nil }
        _ = c.canEvaluatePolicy(.deviceOwnerAuthenticationWithBiometrics, error: nil)
        switch c.biometryType {
        case .faceID: return "Face ID"
        case .touchID: return "Touch ID"
        case .opticID: return "Optic ID"
        default: return "your passcode"
        }
    }

    func launched() { if Self.shouldLock(on: on, away: nil) { lock(); ask() } }

    func scene(_ p: ScenePhase) {
        guard on else { return }
        switch p {
        case .inactive: if !asking { cover() }                       // the app switcher's picture shows the cover, not the screen
        case .background: left = left ?? Date(); cover()
        case .active:
            // back from another app: ask. (Closing Face ID itself also lands here; asking again then would loop.)
            if locked { if left != nil { left = nil; ask() }; return }
            let away = left.map { Date().timeIntervalSince($0) }
            left = nil
            if let away, Self.shouldLock(on: true, away: away) { lock(); ask() } else { uncover() }
        default: break
        }
    }

    /// The switch in Settings: turning it on or off both need you.
    func set(_ v: Bool, done: @escaping (Bool) -> Void) {
        verify(v ? "Lock Triage" : "Turn off the lock") { ok in
            if ok { UserDefaults.standard.set(v, forKey: Self.key) }
            done(ok)
        }
    }

    func ask() {
        guard locked, !asking else { return }
        // the passcode was removed from the phone since: nothing left to check against, so say so and let them in
        guard Self.method != nil else { locked = false; uncover(); return }
        verify("Unlock Triage") { ok in if ok { self.locked = false; self.left = nil; self.uncover() } }
    }

    private func verify(_ why: String, _ done: @escaping (Bool) -> Void) {
        asking = true; note = nil
        LAContext().evaluatePolicy(.deviceOwnerAuthentication, localizedReason: why) { ok, e in
            Task { @MainActor in
                self.asking = false
                if !ok, let e = e as? LAError, e.code != .userCancel, e.code != .systemCancel, e.code != .appCancel { self.note = e.localizedDescription }
                done(ok)
            }
        }
    }

    private func lock() { locked = true; cover() }

    private func cover() {
        guard window == nil, let scene = UIApplication.shared.connectedScenes.compactMap({ $0 as? UIWindowScene }).first else { return }
        let w = UIWindow(windowScene: scene)
        w.windowLevel = .alert + 1
        w.rootViewController = UIHostingController(rootView: LockScreen())
        w.isHidden = false
        window = w
    }
    private func uncover() { guard !locked else { return }; window?.isHidden = true; window = nil }
}

private struct LockScreen: View {
    @ObservedObject private var lock = AppLock.shared
    @ObservedObject private var theme = ThemeModel.shared
    var body: some View {
        VStack(spacing: 18) {
            Image(systemName: "lock.fill").font(.system(size: 44)).foregroundStyle(theme.buttonTint).accessibilityHidden(true)
            if lock.locked {
                Text("Triage is locked").font(.title2.weight(.semibold))
                if let n = lock.note { Text(n).font(.subheadline).foregroundStyle(.secondary).multilineTextAlignment(.center) }
                Button("Unlock") { lock.ask() }.buttonStyle(.borderedProminent).controlSize(.large)
            }
        }
        .padding(32)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .themeBackdrop()
        .preferredColorScheme(theme.palette.scheme)
        .tint(theme.buttonTint)
    }
}
