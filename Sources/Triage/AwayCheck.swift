import Foundation
import CoreGraphics
import ApplicationServices

/// "Ready for away?": once your iPhone leaves home Wi-Fi, can it reach this Mac, see the screen and control it?
/// Settings › iPhone shows it before you leave, and the phone gets the same verdict in the hello.
struct AwayCheck {
    let reachable: Bool
    /// One sentence when it isn't.
    let reachWhy: String
    let screen: Bool
    let control: Bool
    var ready: Bool { reachable && screen && control }

    /// The "Reach this Mac from anywhere" setting, where this build has one. Read loosely (any of its likely keys),
    /// so this works with or without it; nil when there's no such setting.
    static var anywhereSetting: Bool? {
        for k in ["remote.anywhere", "remote.reachAnywhere", "remote.internet"] {
            if let v = UserDefaults.standard.object(forKey: k) as? Bool { return v }
        }
        return nil
    }

    static func now() -> AwayCheck {
        let mode = RemoteServer.shared.mode
        let door = PortMap.tcp.mapped != nil || PortMap.udp.mapped != nil || Introducer.shared.connected
        let reach: (Bool, String)
        if mode == .off { reach = (false, "iPhone access is off, so nothing can reach this Mac.") }
        else if anywhereSetting == false { reach = (false, "Reach this Mac from anywhere is off, so your iPhone only connects on your home Wi-Fi.") }
        else if door { reach = (true, "") }
        else { reach = (false, "Your router blocks outside connections. Turn on UPnP or NAT-PMP in its settings, then check again.") }
        return AwayCheck(reachable: reach.0, reachWhy: reach.1, screen: CGPreflightScreenCaptureAccess(), control: AXIsProcessTrusted())
    }

    /// For the phone. Extra keys are ignored by older phones; all true means "Works away from home".
    var wire: [String: Any] { ["ready": ready, "reachable": reachable, "screen": screen, "control": control] }
}
