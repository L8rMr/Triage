import SwiftUI

/// Your Stats: what Triage did, by day, week, month, and year.
struct StatsView: View {
    /// For pictures.
    static var showing: String?
    private static let made = Tally.sample(Clock.now)
    @ObservedObject private var tally = Shots.active || SystemMonitor.demo ? StatsView.made : Tally.shared ?? Tally(nil)
    @State private var span = StatsView.showing ?? "week"
    @State private var picked = "space.deleted"
    @State private var back = 0
    @State private var asking: String?

    private var now: Date { Shots.active || SystemMonitor.demo ? Clock.now : Date() }
    private var p: StatSpan { Tally.period(span, back, now) }

    var body: some View {
        ToolPage(tool: .stats, finding: tally.headline(p)) {
            ThemeSegments(selection: Binding(get: { span }, set: { span = $0; back = 0 }), options: [("day", "Day"), ("week", "Week"), ("month", "Month"), ("year", "Year"), ("all", "All")]).frame(minWidth: 330)
        } content: {
            ScrollView {
                VStack(alignment: .leading, spacing: 18) {
                    if span != "all" { chart }
                    LazyVGrid(columns: [GridItem(.adaptive(minimum: 330), spacing: 24, alignment: .top)], alignment: .leading, spacing: 18) { ForEach(Tally.groups, id: \.self) { group($0) } }
                    Text("Counting since \(began). Heart rate, screen time, and crashes go back a little further. Only numbers are kept, never names or what's in anything, and they stay on this Mac.").font(.ui(size: 11)).foregroundStyle(Theme.ink2).fixedSize(horizontal: false, vertical: true)
                    Button("Start Over…") { asking = "over" }
                }
                .padding(.bottom, 20)
            }
        }
        .onAppear { if !Shots.active { Tally.bringIn() } }
        .question($asking) { _ in Question(title: "Start counting from zero?", text: "Everything counted so far goes. You can't undo this.", answers: [.init(label: "Start Over", danger: true) { if !Shots.active { tally.startOver(); back = 0 } }]) }
    }
    private var began: String { let f = DateFormatter(); f.locale = Locale(identifier: "en_US_POSIX"); f.dateFormat = "yyyy-MM-dd"; return f.date(from: tally.began).map { $0.formatted(date: .long, time: .omitted) } ?? tally.began }
    private var chart: some View {
        let s = Tally.named(picked), first = tally.furthest(span, now), l = Tally.page(span, back).map { (back: $0, span: Tally.period(span, $0, now)) }.map { (back: $0.back, label: $0.span.short, name: $0.span.name, v: tally.sum(s, $0.span)) }, most = l.map(\.v).max() ?? 0
        return VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 8) {
                Text(p.name).font(.ui(size: 15, weight: .semibold)); Spacer(minLength: 8)
                if back < first { Button("Earlier") { back += 1 } }; if back > 0 { Button("Later") { back -= 1 } }
            }
            Heading("\(Tally.title(s)) by \(span)", note: most > 0 ? "The most was \(Tally.say(s, most))." : "Nothing yet. Pick anything below to see it here.")
            HStack(alignment: .bottom, spacing: 0) {
                ForEach(l, id: \.back) { b in
                    Button { back = b.back } label: {
                        VStack(spacing: 5) {
                            RoundedRectangle(cornerRadius: Skins.current.native ? 4 : 0).fill(b.back == back ? Theme.accent : Theme.accent.opacity(0.4)).frame(maxWidth: 36).frame(height: most > 0 && b.v > 0 ? max(3, 110 * b.v / most) : 0)
                            Text(b.label).font(.ui(size: 11)).foregroundStyle(b.back == back ? Theme.ink : Theme.ink2).lineLimit(1).fixedSize()
                        }
                        .frame(maxWidth: .infinity, minHeight: 130, alignment: .bottom).contentShape(Rectangle())
                    }
                    .buttonStyle(.plain).help("\(b.name): \(Tally.say(s, b.v))").accessibilityLabel("\(b.name), \(Tally.say(s, b.v))")
                }
            }
        }
    }
    private func group(_ g: String) -> some View {
        let l = Tally.all.filter { $0.group == g }
        return VStack(alignment: .leading, spacing: 8) { Heading(g); VStack(spacing: 0) { ForEach(Array(l.enumerated()), id: \.element.id) { i, s in line(s, i == 0) } }.glass(12, .group) }
    }
    private func line(_ s: Stat, _ first: Bool) -> some View {
        let v = tally.sum(s, p), before = Tally.period(span, back + 1, now), was = span == "all" ? 0 : tally.sum(s, before), on = s.id == picked && span != "all"
        return Button { picked = s.id } label: {
            VStack(spacing: 0) {
                if !first { Hairline(inset: 14) }
                HStack(spacing: 12) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(s.name).font(.ui(size: 13)).fixedSize(horizontal: false, vertical: true)
                        if was > 0 { Text("\(before.name): \(Tally.say(s, was))").font(.ui(size: 12)).foregroundStyle(Theme.ink2) }
                    }
                    Spacer(minLength: 8)
                    Text(Tally.say(s, v)).font(.ui(size: 13, weight: on ? .bold : .regular)).foregroundStyle(v > 0 ? Theme.ink : Theme.ink2)
                }
                .padding(.horizontal, 14).padding(.vertical, 7).frame(minHeight: 40)
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain).disabled(span == "all").accessibilityAddTraits(on ? .isSelected : [])
    }
}
