import SwiftUI

/// Your Stats: what Triage did on the computer, by day, week, month, and year. The computer counts, keeps it, and says it in
/// words; this only draws it, and nothing of it stays on the phone.
struct StatsR: Decodable {
    struct Row: Decodable, Identifiable { var id: String; var name: String; var title: String; var value: String; var some: Bool; var was: String; var bars: [Double]; var says: [String]; var most: String }
    struct Group: Decodable { var title: String; var rows: [Row] }
    var span: String; var back: Int; var name: String; var headline: String; var began: String; var more: Bool
    var labels: [String]; var names: [String]; var at: [Int]; var groups: [Group]
}

struct StatsScreen: View {
    @EnvironmentObject var link: MacLink
    @State private var span = "week"
    @State private var back = 0
    @State private var picked = "space.deleted"
    @State private var stats: StatsR?
    @State private var error: String?
    @State private var toast: String?

    private var old: Bool { !link.supports("toolStats") }
    private var one: StatsR.Row? { stats?.groups.flatMap(\.rows).first { $0.id == picked } }

    var body: some View {
        Page("Your Stats", sentence: stats?.headline, help: "What Triage did on the \(W.mac): space, apps, files, AI agents, and phones. Tap one to see it on the chart. Only numbers are kept, and they stay on the \(W.mac).") {
            if old { EmptyNote("info", "Update Triage on the \(W.mac) to use this") } else {
                Section { Choose("Show", Binding(get: { span }, set: { span = $0; back = 0 }), [("Day", "day"), ("Week", "week"), ("Month", "month"), ("Year", "year"), ("All", "all")]).lineLimit(1).minimumScaleFactor(0.5).clearRow() }
                if let s = stats {
                    if !s.at.isEmpty, let one { Section { chart(s, one) } header: { Text("\(one.title) by \(s.span)").head() } footer: { Text(one.bars.contains { $0 > 0 } ? "The most was \(one.most)." : "Nothing yet. Tap anything below to see it here.").head() } }
                    ForEach(s.groups, id: \.title) { g in Section { ForEach(g.rows) { row($0, s.at.isEmpty) } } header: { Text(g.title).head() } }
                    Section { Text("Counting since \(began(s.began)).").type(.footnote).foregroundStyle(Color.quiet).clearRow() }
                } else { Waiting("Adding it up…") }
            }
        }
        .toolChrome(error: $error, toast: $toast)
        .refreshable { await load() }
        .task(id: "\(span) \(back) \(old)") { await load() }
    }

    private func load() async {
        guard !old else { return }
        do { if let r: StatsR = decode(try await link.call("toolStats", ["span": span, "back": back], timeout: 30)), r.span == span { stats = r } }
        catch { if !Task.isCancelled { self.error = error.localizedDescription } }
    }
    private func began(_ s: String) -> String {
        let f = DateFormatter(); f.locale = Locale(identifier: "en_US_POSIX"); f.dateFormat = "yyyy-MM-dd"
        return f.date(from: s).map { $0.formatted(date: .long, time: .omitted) } ?? s
    }

    @ViewBuilder private func chart(_ s: StatsR, _ r: StatsR.Row) -> some View {
        HStack(spacing: 8) {
            Text(s.name).type(.subheadline.weight(.semibold)); Spacer(minLength: 8)
            if s.more { Button("Earlier") { back = s.back + 1 }.buttonStyle(.small) }
            if s.back > 0 { Button("Later") { back = s.back - 1 }.buttonStyle(.small) }
        }
        let most = r.bars.max() ?? 0, n = min(r.bars.count, s.at.count, s.labels.count, s.names.count, r.says.count)
        HStack(alignment: .bottom, spacing: 0) {
            ForEach(0..<n, id: \.self) { i in
                let on = s.at[i] == s.back
                Button { back = s.at[i] } label: {
                    VStack(spacing: 5) {
                        Rectangle().fill(on ? Color.phosphor : Color.phosphor.opacity(0.4)).frame(maxWidth: 26).frame(height: most > 0 && r.bars[i] > 0 ? max(3, 110 * r.bars[i] / most) : 0).padding(.horizontal, 2)
                        // every other one, and never bigger: twelve dates side by side don't fit a phone
                        Text((n - 1 - i) % 2 == 0 || n < 7 ? s.labels[i] : " ").type(.caption2).foregroundStyle(on ? Color.ink : Color.quiet).lineLimit(1).fixedSize().frame(width: 10).dynamicTypeSize(...DynamicTypeSize.large)
                    }
                    .frame(maxWidth: .infinity, minHeight: 132, alignment: .bottom).contentShape(Rectangle())
                }
                .buttonStyle(.plain).accessibilityLabel("\(s.names[i]), \(r.says[i])").accessibilityAddTraits(on ? .isSelected : [])
            }
        }
    }

    private func row(_ r: StatsR.Row, _ all: Bool) -> some View {
        Button { picked = r.id } label: {
            HStack(spacing: 10) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(r.name).type(.subheadline).foregroundStyle(Color.ink)
                    if !r.was.isEmpty { Text(r.was).type(.caption).foregroundStyle(Color.quiet) }
                }
                Spacer(minLength: 8)
                Text(r.value).type(.subheadline.weight(r.id == picked && !all ? .bold : .regular).monospacedDigit()).foregroundStyle(r.some ? Color.ink : Color.quiet)
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain).disabled(all).accessibilityElement(children: .combine).accessibilityAddTraits(r.id == picked && !all ? .isSelected : [])
    }
}
