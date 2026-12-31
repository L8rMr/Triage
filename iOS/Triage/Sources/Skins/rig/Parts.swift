import SwiftUI

// Small helpers for Rig, Save Point, Daybook, and Flip: no look of their own.

/// Home's news, and nothing at all (not even a gap) on the many days there is none.
struct NewsIfAny: View {
    let news: AnyView
    var pad: CGFloat = Skins.tokens.pad
    var body: some View {
        Group(subviews: news) { all in
            if !all.isEmpty { VStack(alignment: .leading, spacing: 12) { all }.padding(.horizontal, pad).frame(maxWidth: .infinity, alignment: .leading) }
        }
    }
}

/// "268 GB free" as its number and the rest, "82%, not plugged in" as "82", "%", and what's after the comma.
struct ReadingParts {
    let number: String, unit: String, more: String
    init(_ s: String) {
        let digits = s.prefix { $0.isNumber || $0 == "." || $0 == "," }
        let cut = s.dropFirst(digits.count).components(separatedBy: ", ")
        number = String(digits)
        unit = cut[0].trimmingCharacters(in: .whitespaces)
        more = cut.dropFirst().joined(separator: ", ")
    }
    /// "of 36 GB", where there's no room for "used".
    var short: String { unit.hasSuffix(" used") ? String(unit.dropLast(5)) : unit }
}

/// The page's four actions, or the pinned tools, in one row: two when the text is very large.
struct FourAcross<D: RandomAccessCollection, V: View>: View where D.Element: Identifiable {
    let data: D
    var gap: CGFloat = 0
    var most = 4
    @ViewBuilder let one: (D.Element) -> V
    @Environment(\.dynamicTypeSize) private var type
    var body: some View {
        LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: gap, alignment: .top), count: type >= .accessibility1 ? min(2, most) : most), spacing: 12) { ForEach(data) { one($0) } }
    }
}

/// Columns whose rows are the same height, one column when the text is large.
struct PairedRows<D: Identifiable, V: View>: View {
    let data: [D]
    var columns = 2
    var gap: CGFloat = 0, line: CGFloat = 0
    /// Whether a last one alone takes the whole row.
    var fill = true
    @ViewBuilder let one: (D) -> V
    @Environment(\.dynamicTypeSize) private var type
    var body: some View {
        let n = type >= .xxLarge ? 1 : columns
        VStack(spacing: line) {
            ForEach(Array(stride(from: 0, to: data.count, by: n)), id: \.self) { i in row(i, n) }
        }
    }
    private func row(_ i: Int, _ n: Int) -> some View {
        let here = Array(data[i..<min(i + n, data.count)]), empty = fill ? 0 : n - here.count
        return HStack(spacing: gap) {
            ForEach(here) { one($0).frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top) }
            ForEach(0..<empty, id: \.self) { _ in Color.clear.frame(maxWidth: .infinity, maxHeight: 1) }
        }
        .fixedSize(horizontal: false, vertical: true)
    }
}

/// The kit's icon for each of Heart's readings.
enum HeartIcon {
    static func of(_ id: String) -> String { ["cpu": "processor", "mem": "memory", "disk": "storage", "thermal": "sensors", "battery": "battery", "gpu": "game", "net": "network"][id] ?? "info" }
}

/// Heart's Keep Awake, with its switch in the look's own drawing.
struct AwakeSwitch: View {
    let m: HeartModel
    var body: some View {
        Toggle(isOn: m.awake) {
            VStack(alignment: .leading, spacing: 0) { Text("Keep Awake").type(.body.weight(.bold)); Text("So you can reach it from anywhere").type(.footnote).foregroundStyle(Color.quiet) }
        }
        .disabled(!m.canAwake)
    }
}

/// A picture that belongs to the whole screen (a sky, a sheet of plastic), seen through whatever shape it's behind.
struct ScreenPicture: View {
    /// The picture for a screen this big, and the size to draw it at. Asked for often, so keep it.
    let picture: (_ screen: CGSize) -> (image: UIImage, size: CGSize)?
    var body: some View {
        GeometryReader { g in
            let at = g.frame(in: .global)
            if let p = picture(Self.screen) {
                Image(uiImage: p.image).resizable().interpolation(.none).frame(width: p.size.width, height: p.size.height).offset(x: -at.minX, y: -at.minY)
            }
        }
        .clipped().allowsHitTesting(false).accessibilityHidden(true)
    }
    @MainActor private static var screen: CGSize {
        let w = UIApplication.shared.connectedScenes.compactMap { ($0 as? UIWindowScene)?.windows.first }.first
        return w?.bounds.size ?? UIScreen.main.bounds.size
    }
}
