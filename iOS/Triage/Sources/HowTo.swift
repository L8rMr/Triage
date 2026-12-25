import SwiftUI

/// A little ⓘ-style question mark that explains whatever it sits next to, in a sentence or two.
struct HelpTip: View {
    let text: String
    @State private var shown = false

    init(_ text: String) { self.text = text }

    var body: some View {
        Button { shown = true } label: {
            Image(systemName: "questionmark.circle").font(.footnote.weight(.semibold)).foregroundStyle(Color.quiet)
                .frame(minWidth: 44, minHeight: 44).contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel("Help")
        .popover(isPresented: $shown) {
            Text(text)
                .font(.callout)
                .fixedSize(horizontal: false, vertical: true)
                .padding(16)
                .frame(idealWidth: 300, maxWidth: 340)
                .presentationCompactAdaptation(.popover)
        }
    }
}

/// How to use Triage, in as few words as possible.
struct HowToScreen: View {
    private let topics: [(String, String, [String])] = [
        ("Something wrong?", "questionmark.circle", [
            "It's slow: Tools › Running Apps shows what's using the most, with a button to quit it.",
            "It's full: Tools › Free Up Space shows what can safely go.",
            "It won't connect: check that Triage is open on the \(W.mac), that access is on under \(W.phonePage), and that no VPN is running.",
            "Its screen is black: wake it with a tap, then try Settings › Connection Log.",
            "You paid and it's still locked: Settings › Full version › Restore Purchases, or paste the key from your receipt email there.",
            "Still stuck? Write to hello@triage.fyi. A person answers.",
        ]),
        ("Connect", "link", [
            "At home, Triage finds your \(W.mac) on Wi-Fi by itself.",
            "Away, it finds it through your iCloud and connects straight to it. Same Apple ID, no code.",
            "First time on a new phone without iCloud: pair on the same Wi-Fi with the 6-digit code the \(W.mac) shows.",
            "On the \(W.mac): \(W.phonePage) chooses Off, View only, or Full control.",
        ]),
        ("Home", "house", [
            "One sentence says how your \(W.mac) is doing. Anything that needs you comes first, with the button that deals with it.",
            "Tap the pulse for the heart monitor, or Storage, Memory, and Battery for what's behind them.",
            "Tap the computer's name at the top for its volume, sleep, and display, or to switch to another computer.",
            "“Last reading” in amber means you're not connected and the numbers are old.",
        ]),
        ("Remote", "display", [
            "Cursor or Finger, one tap at the top of the controls. Cursor: sliding on the screen moves the pointer, a tap clicks where it is. Finger: tap right where you want to click.",
            "The trackpad below the screen is always a trackpad: one finger moves, tap clicks, two-finger tap right-clicks, two fingers scroll.",
            "Three-finger swipes (or four, in Settings) do Mission Control, App Exposé, and Spaces.",
            "\(W.mac) or iPhone keyboard, also one tap. The \(W.mac) keyboard has the F-row and modifiers: tap a modifier once for the next key, twice to lock. The iPhone keyboard has swipe typing and autocorrect, and it appears on the \(W.mac) as you go. A hardware keyboard works with either.",
            "Shortcuts holds common key combos. Apps opens and switches \(W.mac) apps. Paste pastes your iPhone clipboard on the \(W.mac).",
            "iPhone Duo: half-fold it like a laptop for screen above, keyboard and trackpad below.",
        ]),
        ("Files", "folder", [
            "Browse the \(W.mac)'s folders. Tap a file to open it; long-press for Share, Open on \(W.mac), Move, Rename, Info, and more.",
            "Ask in plain words: “pdfs from last month”, “largest videos”.",
            "Send files and photos to the \(W.mac) from the ••• menu.",
        ]),
        ("Tools", "wrench.and.screwdriver", [
            "Search for what you want to do: “sign”, “slow”, “quieter”.",
            "Touch and hold a tool to pin it to the top, four at most.",
            "Anything that deletes goes to the \(W.mac)'s \(W.trash) first, so it can be undone.",
        ]),
        ("Alerts", "bell", [
            "The bell at the top holds questions from AI agents, changes you can undo for a day, and every alert this phone got.",
            "Choose what to hear about at the bottom of that page.",
        ]),
        ("Widgets", "square.grid.2x2", [
            "Long-press the Home Screen › + › Triage. Long-press a widget › Edit to choose what it shows.",
            "Live while Triage is open. When it's closed, iOS refreshes them every 15 minutes or so; tap one to refresh now.",
        ]),
        ("Settings", "gearshape", [
            "Theme: match the \(W.mac) or pick your own. Widgets follow it.",
            "Remote: picture quality, pointer speed, gestures, and key clicks.",
        ]),
    ]

    var body: some View {
        List {
            Group {
                ForEach(topics, id: \.0) { t in
                    Section {
                        ForEach(t.2, id: \.self) { line in
                            Text(line).font(.subheadline).fixedSize(horizontal: false, vertical: true)
                        }
                    } header: { Label(t.0, systemImage: t.1).foregroundStyle(Color.quiet) }
                }
                Section { Text("Tap any question mark in the app for a quick explanation of what's next to it.").font(.footnote).foregroundStyle(Color.quiet) }
            }
            .listRowBackground(Color.glass700)      // the theme's card, not iOS gray
        }
        .listStyle(.insetGrouped)
        .scrollContentBackground(.hidden)
        .themeBackdrop()
        .navigationTitle("How to").navigationBarTitleDisplayMode(.inline)
    }
}

extension View {
    /// A question mark in the top bar that explains this screen.
    func helpTip(_ text: String) -> some View {
        toolbar { ToolbarItem(placement: .topBarTrailing) { HelpTip(text) } }
    }
}
