import SwiftUI
import UIKit

// MARK: - "Get Triage for your computer"
//
// A phone can't scan its own screen, so instead of a QR: the short address, big, plus Share, Copy and "Email me the
// link". https://triage.fyi/get/ sends a Mac to the .dmg and a PC to the Microsoft Store.
// In Settings always; on the connect screen while no computer has ever been paired.

enum GetComputer {
    static let url = URL(string: "https://triage.fyi/get/?from=iphone")!
    static let short = "triage.fyi/get"
    static let subject = "Triage for your computer"
    /// mailto: with no address, so Mail opens with the person's own account and they pick themselves.
    static let mailto: URL = {
        var c = URLComponents(string: "mailto:")!
        c.queryItems = [URLQueryItem(name: "subject", value: subject),
                        URLQueryItem(name: "body", value: "Open this on your Mac or PC: https://triage.fyi/get/")]
        return c.url!
    }()
}

/// The three ways to move the link to a computer, shared by both places.
private struct GetComputerActions: View {
    @State private var copied = false
    var body: some View {
        ShareLink(item: GetComputer.url, subject: Text(GetComputer.subject), message: Text("Triage for Mac and PC")) {
            Label("Share Link", systemImage: "square.and.arrow.up")
        }
        Button {
            UIPasteboard.general.url = GetComputer.url
            copied = true
            Task { try? await Task.sleep(for: .seconds(2)); copied = false }
        } label: { Label(copied ? "Copied" : "Copy Link", systemImage: copied ? "checkmark" : "doc.on.doc") }
        Link(destination: GetComputer.mailto) { Label("Email Me the Link", systemImage: "envelope") }
    }
}

/// Settings › Get Triage for your computer.
struct GetComputerSection: View {
    var body: some View {
        Section {
            Text(GetComputer.short).font(.system(size: 30, weight: .bold, design: .rounded)).foregroundStyle(Color.phosphor)
                .textSelection(.enabled).accessibilityLabel("triage dot f y i slash get")
            GetComputerActions()
        } header: { Text("Get Triage for your computer") } footer: {
            Text("Type that on your Mac or PC, or send it there. It picks the right download: the Mac app, or the Microsoft Store on a PC.")
        }
    }
}

/// The connect screen's card, while this phone has never paired a computer.
struct GetComputerCard: View {
    var body: some View {
        Card {
            VStack(alignment: .leading, spacing: 10) {
                Label("No Triage on your computer yet?", systemImage: "laptopcomputer.and.arrow.down").font(.headline)
                Text("On your Mac or PC, go to").font(.subheadline).foregroundStyle(.secondary)
                Text(GetComputer.short).font(.system(size: 34, weight: .bold, design: .rounded)).foregroundStyle(Color.phosphor)
                    .minimumScaleFactor(0.6).lineLimit(1).textSelection(.enabled).accessibilityLabel("triage dot f y i slash get")
                Text("or send yourself the link:").font(.subheadline).foregroundStyle(.secondary)
                ViewThatFits(in: .horizontal) {
                    HStack(spacing: 10) { GetComputerActions() }
                    VStack(alignment: .leading, spacing: 8) { GetComputerActions() }
                }
                .buttonStyle(.bordered).font(.footnote)
            }
        }
    }
}
