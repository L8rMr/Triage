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

    static func on(_ c: Color, _ scheme: ColorScheme) -> Color {
        let ui = UIColor(c).resolvedColor(with: UITraitCollection(userInterfaceStyle: scheme == .dark ? .dark : .light))
        var r: CGFloat = 0, g: CGFloat = 0, b: CGFloat = 0, a: CGFloat = 0
        ui.getRed(&r, green: &g, blue: &b, alpha: &a)
        return whiteReads(on: luminance(r, g, b)) ? .white : Palette.hex(0x06231B)
    }
}

/// The main button on a page: filled, full width unless told otherwise, with words you can read on any color.
struct MainButton: ButtonStyle {
    enum Kind { case main, soft, danger }
    var kind: Kind = .main
    var wide = true
    @Environment(\.colorScheme) private var scheme
    @Environment(\.isEnabled) private var enabled

    func makeBody(configuration c: Configuration) -> some View {
        let p = ThemeModel.current
        let fill: Color = kind == .soft ? Color.primary.opacity(0.08) : kind == .danger ? p.warn : ThemeModel.shared.buttonTint
        c.label
            .font(.headline)
            .multilineTextAlignment(.center)
            .foregroundStyle(kind == .soft ? Color.primary : Readable.on(fill, scheme))
            .padding(.horizontal, 18).padding(.vertical, 13)
            .frame(maxWidth: wide ? .infinity : nil, minHeight: 50)
            .background(fill, in: RoundedRectangle(cornerRadius: p.radius >= 12 ? 25 : p.radius, style: .continuous))
            .opacity(enabled ? c.isPressed ? 0.75 : 1 : 0.4)
            .contentShape(Rectangle())
    }
}

extension Text {
    /// A list section's heading or note: iOS's own gray is too faint to read on these backgrounds.
    func head() -> some View { foregroundStyle(Color.quiet).textCase(nil) }
}

/// The big plain sentence a screen opens with.
struct Headline: View {
    let text: String
    init(_ text: String) { self.text = text }
    var body: some View {
        Text(text).font(.largeTitle.weight(.bold)).fixedSize(horizontal: false, vertical: true).accessibilityAddTraits(.isHeader)
    }
}

/// A group's name, in the page's own words.
struct GroupLabel: View {
    let text: String
    init(_ text: String) { self.text = text }
    var body: some View {
        Text(text).font(.subheadline.weight(.semibold)).foregroundStyle(Color.quiet)
            .frame(maxWidth: .infinity, alignment: .leading).accessibilityAddTraits(.isHeader)
    }
}

/// A round button with its word under it.
struct RoundAction: View {
    let title: String, symbol: String
    var square = false
    @ScaledMetric(relativeTo: .body) private var size: CGFloat = 60
    var body: some View {
        let p = ThemeModel.current
        let side = min(size, 84)
        VStack(spacing: 8) {
            Image(systemName: symbol).font(.system(size: side * 0.36, weight: .medium)).foregroundStyle(Color.phosphor)
                .frame(width: side, height: side)
                .background(p.card, in: RoundedRectangle(cornerRadius: p.radius < 12 ? p.radius : square ? 18 : side / 2, style: .continuous))
                .overlay { if p.cardStyle != .quiet { RoundedRectangle(cornerRadius: p.radius < 12 ? p.radius : square ? 18 : side / 2, style: .continuous).strokeBorder(p.stroke) } }
            Text(title).font(.footnote.weight(.medium)).multilineTextAlignment(.center).foregroundStyle(Color.primary)
                .fixedSize(horizontal: false, vertical: true)
        }
        .frame(maxWidth: .infinity, alignment: .top)
        .contentShape(Rectangle())
        .accessibilityElement(children: .combine)
    }
}

/// A thin level: the text color when all is well, and only amber or red when it isn't.
struct LevelLine: View {
    let fraction: Double
    var stress: Double = 0
    var body: some View {
        GeometryReader { g in
            ZStack(alignment: .leading) {
                Capsule().fill(Color.primary.opacity(0.1))
                Group {
                    if ThemeModel.current.oneBit { VitalFill(stress: stress) } else { stress >= 0.75 ? Color.coral : stress >= 0.6 ? Color.amber : Color.primary }
                }
                .frame(width: max(4, g.size.width * min(max(fraction, 0), 1))).clipShape(Capsule())
            }
        }
        .frame(height: ThemeModel.current.oneBit ? 7 : 3)
        .accessibilityHidden(true)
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
                Rectangle().fill(Color.primary.opacity(0.16)).frame(height: 2).offset(y: 14)
                BeatShape().trim(from: 0, to: drawn)
                    .stroke(Color.phosphor, style: .init(lineWidth: 2.6, lineCap: .round, lineJoin: .round))
            }
            .frame(height: 140)
            .accessibilityHidden(true)
            VStack(spacing: 8) {
                Text("Connected to \(name)").font(.title.weight(.bold)).multilineTextAlignment(.center)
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
                HStack(spacing: 14) {
                    Text(o.title).font(.subheadline.weight(.medium)).lineLimit(2)
                    Spacer(minLength: 0)
                    Button("Undo") { Task { await undo.undo(o.id, on: o.computer) } }.font(.subheadline.weight(.bold)).frame(minHeight: 44)
                }
                .padding(.leading, 18).padding(.trailing, 16)
                .background(.regularMaterial, in: Capsule())
                .padding(.horizontal, 16)
                .transition(.move(edge: .bottom).combined(with: .opacity))
            } else if let s = undo.said {
                Text(s).font(.subheadline.weight(.medium)).multilineTextAlignment(.center)
                    .padding(.horizontal, 18).padding(.vertical, 12)
                    .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 22, style: .continuous))
                    .padding(.horizontal, 16).transition(.opacity)
            }
        }
        .animation(.snappy, value: undo.offer).animation(.snappy, value: undo.said)
    }
}
