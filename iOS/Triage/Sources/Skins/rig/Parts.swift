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
            ForEach(here) { one($0).frame(maxWidth: .infinity, maxHeight: .infinity) }
            ForEach(0..<empty, id: \.self) { _ in Color.clear.frame(maxWidth: .infinity, maxHeight: 1) }
        }
        .fixedSize(horizontal: false, vertical: true)
    }
}
