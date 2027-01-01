import SwiftUI
import AppKit
import CoreImage

// MARK: - "Get Triage on your phone"
//
// A QR for https://triage.fyi/get/?from=mac: the page sends an iPhone to the App Store (TestFlight for now) and an
// Android phone to the APK, so one code works for both. Made here with CoreImage; nothing is fetched.
// Always in Settings › Phone; on Home too until a phone has paired once, or the person closes it.

enum GetPhone {
    static let url = URL(string: "https://triage.fyi/get/?from=mac")!
    static let iPhoneURL = URL(string: "https://triage.fyi/get/?p=ios&from=mac")!
    static let androidURL = URL(string: "https://triage.fyi/get/?p=android&from=mac")!

    /// Black on white, one pixel per module; draw it with .interpolation(.none) so it stays sharp.
    static let qr: CGImage? = {
        guard let f = CIFilter(name: "CIQRCodeGenerator") else { return nil }
        f.setValue(Data(url.absoluteString.utf8), forKey: "inputMessage")
        f.setValue("M", forKey: "inputCorrectionLevel")
        guard let out = f.outputImage else { return nil }
        return CIContext().createCGImage(out, from: out.extent)
    }()
}

struct GetPhoneCard: View {
    /// Home shows a close button; Settings doesn't.
    var onClose: (() -> Void)? = nil

    var body: some View {
        HStack(alignment: .center, spacing: 18) {
            if let qr = GetPhone.qr {
                Image(decorative: qr, scale: 1).interpolation(.none).resizable().scaledToFit()
                    .frame(width: 112, height: 112)
                    .padding(8).background(Color.white, in: RoundedRectangle(cornerRadius: 10, style: .continuous)).natural()
                    .accessibilityLabel("QR code for triage.fyi/get")
            }
            VStack(alignment: .leading, spacing: 6) {
                Text("Get Triage on your phone").font(.ui(size: 17, weight: .semibold))
                Text("Point your phone's camera at the code. It opens the right place for an iPhone or an Android phone. Then pair it here in a minute: vitals on your home screen, and help from the couch.")
                    .font(.ui(size: 12)).foregroundStyle(Theme.ink2).fixedSize(horizontal: false, vertical: true)
                HStack(spacing: 8) {
                    Button("iPhone") { NSWorkspace.shared.open(GetPhone.iPhoneURL) }
                    Button("Android") { NSWorkspace.shared.open(GetPhone.androidURL) }
                    Text("or type triage.fyi/get").foregroundStyle(Theme.ink2).textSelection(.enabled)
                }
                .font(.ui(size: 12, weight: .medium))
            }
            Spacer(minLength: 0)
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .glass(12)
        .overlay(alignment: .topTrailing) {
            if let onClose {
                Button(action: onClose) { Icon("xmark").font(.system(size: 11, weight: .semibold)) }
                    .buttonStyle(.quiet).foregroundStyle(Theme.ink2).padding(10)
                    .help("Hide this. It stays in Settings › Phone.")
                    .accessibilityLabel("Hide Get Triage on your phone")
            }
        }
    }
}

/// Home's copy: only until a phone has paired once, and never again after it's closed.
struct GetPhoneHomeCard: View {
    @ObservedObject private var remote = RemoteServer.shared
    @AppStorage("getPhone.dismissed") private var dismissed = false
    @AppStorage("getPhone.everPaired") private var everPaired = false

    var body: some View {
        // everPaired is set by RemoteServer when a phone pairs (or paired phones load), so forgetting them all later
        // doesn't bring this back
        if !Shots.active && !dismissed && !everPaired && remote.devices.isEmpty {
            GetPhoneCard { withAnimation { dismissed = true } }
        }
    }
}
