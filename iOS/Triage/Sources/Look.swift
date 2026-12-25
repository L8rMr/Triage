import SwiftUI
import UIKit

// MARK: - The look: a quiet page, one living line, and few colors
//
// Green means the pulse, the selected thing, or the main button. Everything else is text on cards.

/// Left-handed (Settings › This iPhone): the controls under your thumb swap sides.
private struct Handed: ViewModifier {
    @AppStorage("left.handed") private var left = false
    func body(content: Content) -> some View { content.environment(\.layoutDirection, left ? .rightToLeft : .leftToRight) }
}
extension View { func handed() -> some View { modifier(Handed()) } }

/// Text that can be read on a colored button, whatever the color (the themes' own, or one picked in Settings).
enum Readable {
    /// WCAG relative luminance, 0 black to 1 white.
    static func luminance(_ r: Double, _ g: Double, _ b: Double) -> Double {
        func f(_ v: Double) -> Double { v <= 0.03928 ? v / 12.92 : pow((v + 0.055) / 1.055, 2.4) }
        return 0.2126 * f(r) + 0.7152 * f(g) + 0.0722 * f(b)
    }
    /// White when it reads at 4.5:1 or better than black does; otherwise near-black.
    static func whiteReads(on l: Double) -> Bool { 1.05 / (l + 0.05) >= 4.5 || 1.05 / (l + 0.05) >= (l + 0.05) / 0.05 }

    /// The first of these colors that can be read on every one of the grounds (4.5:1), light and dark each decided alone.
    static func first(_ colors: [Color], on grounds: [Color], or ink: Color) -> Color {
        Color(uiColor: UIColor { mode in
            func parts(_ c: Color) -> [CGFloat] {
                var r: CGFloat = 0, g: CGFloat = 0, b: CGFloat = 0, a: CGFloat = 0
                UIColor(c).resolvedColor(with: mode).getRed(&r, green: &g, blue: &b, alpha: &a)
                return [r, g, b, a]
            }
            /// See-through colors count as what they look like over what's under them.
            func over(_ c: [CGFloat], _ under: [CGFloat]) -> [CGFloat] {
                let a = c[3], b = 1 - c[3]
                return [c[0] * a + under[0] * b, c[1] * a + under[1] * b, c[2] * a + under[2] * b, 1]
            }
            func light(_ c: [CGFloat]) -> Double { luminance(Double(c[0]), Double(c[1]), Double(c[2])) }
            let page = grounds.first.map { over(parts($0), [1, 1, 1, 1]) } ?? [1, 1, 1, 1], under = grounds.map { over(parts($0), page) }
            let good = colors.first { c in
                under.allSatisfy { g in let x = light(over(parts(c), g)), y = light(g); return (max(x, y) + 0.05) / (min(x, y) + 0.05) >= 4.5 }
            }
            return UIColor(good ?? ink).resolvedColor(with: mode)
        })
    }

    static func on(_ c: Color, _ scheme: ColorScheme) -> Color {
        let ui = UIColor(c).resolvedColor(with: UITraitCollection(userInterfaceStyle: scheme == .dark ? .dark : .light))
        var r: CGFloat = 0, g: CGFloat = 0, b: CGFloat = 0, a: CGFloat = 0
        ui.getRed(&r, green: &g, blue: &b, alpha: &a)
        return whiteReads(on: luminance(r, g, b)) ? .white : Palette.hex(0x06231B)
    }
}

extension Text {
    /// A section's heading or note, in the page's own words: the look sets its size and color.
    func head() -> some View { textCase(nil) }
}

/// The big plain sentence a screen opens with, where there's no page header to say it.
struct Headline: View {
    let text: String, small: Bool
    init(_ text: String, small: Bool = false) { self.text = text; self.small = small }
    var body: some View {
        Text(text).type(small ? .title : .largeTitle).foregroundStyle(Color.ink).fixedSize(horizontal: false, vertical: true).accessibilityAddTraits(.isHeader)
    }
}

/// A group's name, where the group isn't a Section.
struct GroupLabel: View {
    let text: String
    init(_ text: String) { self.text = text }
    var body: some View {
        Text(text).type(.headline).foregroundStyle(Color.ink).frame(maxWidth: .infinity, alignment: .leading).accessibilityAddTraits(.isHeader)
    }
}

// MARK: - The first beat

/// One heartbeat across the whole phone, drawn once: the moment a computer answers for the first time.
struct BeatShape: Shape {
    func path(in r: CGRect) -> Path {
        let mid = r.height * 0.6, w = r.width, h = r.height
        // (share of the width, height above the line as a share of the height)
        let pts: [(CGFloat, CGFloat)] = [(0, 0), (0.38, 0), (0.41, 0.07), (0.436, 0), (0.47, 0), (0.49, -0.07), (0.526, 0.52), (0.565, -0.25), (0.59, 0),
                                         (0.637, 0), (0.668, 0.09), (0.70, 0), (1, 0)]
        var p = Path()
        for (i, q) in pts.enumerated() {
            let at = CGPoint(x: r.minX + q.0 * w, y: r.minY + mid - q.1 * h)
            if i == 0 { p.move(to: at) } else { p.addLine(to: at) }
        }
        return p
    }
}

struct FirstBeat: View {
    let name: String
    var done: () -> Void
    @State private var drawn: CGFloat = 0
    @State private var shown = false
    @Environment(\.accessibilityReduceMotion) private var still

    var body: some View {
        VStack(spacing: 0) {
            Spacer()
            ZStack {
                Rectangle().fill(Color.ink.opacity(0.16)).frame(height: 2).offset(y: 14)
                BeatShape().trim(from: 0, to: drawn)
                    .stroke(Color.phosphor, style: .init(lineWidth: 2.6, lineCap: .round, lineJoin: .round))
            }
            .frame(height: 140)
            .accessibilityHidden(true)
            VStack(spacing: 8) {
                Text("Connected to \(name)").type(.title.weight(.bold)).multilineTextAlignment(.center)
                Text("You only pair once.").foregroundStyle(Color.quiet)
            }
            .padding(24)
            .opacity(shown ? 1 : 0)
            Spacer(); Spacer()
            Button("See How It's Doing", action: done).buttonStyle(MainButton()).padding(24).opacity(shown ? 1 : 0)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .themeBackdrop()
        .task {
            if still { withAnimation(.easeOut(duration: 0.4)) { drawn = 1; shown = true }; return }
            withAnimation(.easeInOut(duration: 1.5)) { drawn = 1 }
            try? await Task.sleep(for: .milliseconds(760))
            Pulse.beat(bpm: 60)               // one tap in the hand, as the line jumps
            try? await Task.sleep(for: .milliseconds(420))
            withAnimation(.easeOut(duration: 0.35)) { shown = true }
        }
    }
}

// MARK: - Undo, on the phone

/// The computer says when a change can be put back ("undo" in its answer): offer it here, for long enough to read.
@MainActor final class UndoOffer: ObservableObject {
    static let shared = UndoOffer()
    struct Offer: Equatable { let id: String, title: String, computer: String }
    @Published var offer: Offer?
    @Published var said: String?

    func take(_ d: [String: Any], from computer: String) {
        guard let id = d["undo"] as? String else { return }
        let o = Offer(id: id, title: d["undoTitle"] as? String ?? "Done", computer: computer)
        offer = o
        Task { try? await Task.sleep(for: .seconds(10)); if offer == o { offer = nil } }
    }

    func undo(_ id: String, on computer: String) async {
        offer = nil
        guard let link = Links.shared.link(for: computer), link.phase == .ready else { say("\(Computers.display(computer)) isn't connected. You can still undo it from Alerts for a day."); return }
        do {
            let d = try await link.call("undoRun", ["id": id], timeout: 60)
            let back = d["back"] as? Int ?? 0, stuck = d["stuck"] as? Int ?? 0
            UINotificationFeedbackGenerator().notificationOccurred(stuck == 0 ? .success : .warning)
            if back > 0 { Skins.current.happened(.undone) }
            say(UndoWords.result(back: back, stuck: stuck))
        } catch { say(error.localizedDescription) }
    }

    private func say(_ s: String) {
        said = s
        Task { try? await Task.sleep(for: .seconds(4)); if said == s { said = nil } }
    }
}

enum UndoWords {
    static func result(back: Int, stuck: Int) -> String {
        if stuck == 0 { return back == 1 ? "Put back" : "Put back \(back) files" }
        return (back == 0 ? "Nothing" : "\(back)") + " put back. \(stuck) couldn't be: the name is taken now, or it's open in another app or was moved again."
    }
}

struct UndoBar: View {
    @ObservedObject private var undo = UndoOffer.shared
    var body: some View {
        Group {
            if let o = undo.offer {
                Worn { $0.strip(Strip(text: o.title, action: ("Undo", { Task { await undo.undo(o.id, on: o.computer) } }))) }
                    .transition(.move(edge: .bottom).combined(with: .opacity))
            } else if let s = undo.said {
                Worn { $0.strip(Strip(text: s)) }.transition(.opacity)
            }
        }
        .padding(.horizontal, 16)
        .animation(.snappy, value: undo.offer).animation(.snappy, value: undo.said)
    }
}
