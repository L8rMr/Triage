import SwiftUI
import AppKit

/// Rewind: pick a stretch of time, and see what the Mac was doing.
struct RewindView: View {
    @ObservedObject private var log = HealthLog.shared
    @State private var asks: [PastWindow]?
    @State private var beats: [Beat]?
    @State private var now: PastWindow?
    @State private var chosen = "night"
    @State private var day = Calendar.current.startOfDay(for: RewindView.clock)
    @State private var hour = 12.0
    @State private var find = ""
    @State private var show = "main"
    @State private var keep = PastLog.on
    @State private var asking: String?
    @State private var said: String?
    @State private var turn = 0

    static var clock: Date { Shots.active || SystemMonitor.demo ? Clock.now : Date() }
    private var made: Bool { Shots.active || SystemMonitor.demo }
    private var q: String { find.trimmingCharacters(in: .whitespaces) }
    private var within: [Beat] { guard let w = now else { return [] }; return (beats ?? []).filter { $0.t >= w.from && $0.t <= w.to } }

    var body: some View {
        ToolPage(tool: .rewind, subtitle: now.map(span) ?? "Reading what macOS wrote down.", finding: beats == nil ? "Looking at what happened." : PastSay.headline(within)) {
            HStack(spacing: 8) {
                TextField("Filter", text: $find).textFieldStyle(.roundedBorder).frame(width: 130)
                ThemeSegments(selection: $show, options: [("main", "What mattered"), ("all", "Everything")])
            }
        } content: {
            ScrollView {
                // not a lazy one: see XRayView
                VStack(alignment: .leading, spacing: 18) {
                    if let asks { ThemeSegments(selection: Binding(get: { chosen }, set: pick), options: asks.map { ($0.id, $0.name) } + [("pick", "Pick a time")]).fixedSize() }
                    if chosen == "pick" { time }
                    if beats == nil { HStack(spacing: 10) { Busy(); Text("Reading what macOS wrote down").foregroundStyle(Theme.ink2) }.font(.ui(size: 13)) } else { page }
                }
                .padding(.bottom, 20)
            }
        }
        .task { await begin() }
        .question($asking) { _ in Question(title: "Forget what Triage wrote down?", text: "When apps opened and closed, and when you came and went. What macOS keeps stays.", answers: [.init(label: "Forget", danger: true) { if !made { PastLog.shared.forget(); Task { await begin() } } }]) }
    }

    // MARK: Reading

    private func begin() async {
        if made { asks = PastSay.asks(RewindDemo.beats, Self.clock); beats = RewindDemo.beats; now = asks?.first { $0.id == "night" }; return }
        let c = Calendar.current.dateComponents([.hour, .minute], from: Date()); hour = max(0, (Double(c.hour ?? 12) + Double(c.minute ?? 0) / 60 - 0.5).rounded(.down))
        let l = await withCheckedContinuation { (k: CheckedContinuation<[PastWindow], Never>) in
            Work.quick.async {
                let t = Date(), l = PastLog.shared.since(t.timeIntervalSince1970 - PastLog.keep) + Crashes.read(days: 14).map { Beat(t: $0.when.timeIntervalSince1970, kind: "crash", title: $0.bad ? "The Mac went down" : $0.app) }
                k.resume(returning: PastSay.asks(l, t))
            }
        }
        guard !Task.isCancelled else { return }; asks = l; chosen = l[0].id; see(l[0])
    }
    private func see(_ w: PastWindow) {
        now = w; said = nil; if made { return }; beats = nil; turn += 1; let mine = turn, h = log.samples
        Work.quick.async { let l = PastReader.read(w.from, w.to, health: h); DispatchQueue.main.async { if mine == turn { beats = l } } }
    }
    private func pick(_ id: String) { chosen = id; if id == "pick" { around() } else if let w = asks?.first(where: { $0.id == id }) { see(w) } }
    private var at: Date { Calendar.current.date(bySettingHour: Int(hour), minute: Int((hour - hour.rounded(.down)) * 60), second: 0, of: day) ?? day }
    private func around() { let t = at.timeIntervalSince1970; see(PastWindow(id: "pick", name: "Around then", from: t - 1800, to: t + 1800)) }

    // MARK: Words

    private static func words(_ d: Date) -> String {
        let c = Calendar.current, t = Clock.time(d), n = c.dateComponents([.day], from: c.startOfDay(for: d), to: c.startOfDay(for: clock)).day ?? 0
        return (n == 0 ? "Today" : n == 1 ? "Yesterday" : d.formatted(.dateTime.weekday(.wide).month().day())) + ", " + t
    }
    private func span(_ w: PastWindow) -> String {
        let a = Date(timeIntervalSince1970: w.from), b = Date(timeIntervalSince1970: w.to)
        return "\(Self.words(a)) to \(Calendar.current.isDate(a, inSameDayAs: b) ? Clock.time(b) : Self.words(b))"
    }

    // MARK: Pieces

    private var time: some View {
        HStack(spacing: 12) {
            Button("Day Before") { move(-1) }
            if day < Calendar.current.startOfDay(for: Self.clock) { Button("Day After") { move(1) } }
            Text(Self.words(at)).font(.ui(size: 14, weight: .semibold)).monospacedDigit().frame(minWidth: 190, alignment: .leading)
            Slide(value: $hour, in: 0...23.75, step: 0.25).accessibilityLabel("Time of day").frame(maxWidth: 340)
        }
        // read once the slider rests
        .task(id: hour) { try? await Task.sleep(for: .milliseconds(350)); if !Task.isCancelled, now?.from != at.timeIntervalSince1970 - 1800 { around() } }
    }
    private func move(_ n: Int) { day = Calendar.current.date(byAdding: .day, value: n, to: day) ?? day; around() }

    private func group<T: View>(_ title: String, _ note: String? = nil, @ViewBuilder _ rows: () -> T) -> some View { VStack(alignment: .leading, spacing: 8) { Heading(title, note: note); VStack(spacing: 0) { rows() }.glass(12, .group) } }
    private func row(_ b: Beat, first: Bool) -> some View {
        VStack(spacing: 0) {
            if !first { Hairline(inset: 14) }
            HStack(spacing: 12) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(b.title).font(.ui(size: 13)).fixedSize(horizontal: false, vertical: true)
                    if !b.detail.isEmpty { Text(b.detail).font(.ui(size: 12)).foregroundStyle(Theme.ink2).fixedSize(horizontal: false, vertical: true) }
                }
                Spacer(minLength: 8)
                Text(Date(timeIntervalSince1970: b.t).formatted(date: .omitted, time: .standard).replacingOccurrences(of: "\u{202F}", with: "\u{A0}")).font(.ui(size: 12)).monospacedDigit().foregroundStyle(b.weight >= 7 ? Theme.warn : Theme.ink2)
            }
            .padding(.horizontal, 14).padding(.vertical, 8).frame(minHeight: 42).accessibilityElement(children: .combine)
        }
    }

    @ViewBuilder private var page: some View {
        let all = within, l = PastSay.fold(all.filter { show == "all" || !q.isEmpty || $0.weight >= 2 }).filter { q.isEmpty || $0.title.localizedCaseInsensitiveContains(q) || $0.detail.localizedCaseInsensitiveContains(q) }
        if l.isEmpty { Text(!q.isEmpty ? "Nothing in this stretch matches that." : !all.isEmpty ? "Nothing that matters. Everything shows the small things too." : "Nothing was written down for this stretch. The Mac may have been off, or Triage wasn't open.").font(.ui(size: 13)).foregroundStyle(Theme.ink2) }
        ForEach(hours(Array(l.prefix(500))), id: \.at) { h in group(Self.words(h.at)) { ForEach(Array(h.beats.enumerated()), id: \.offset) { i, b in row(b, first: i == 0) } } }
        if l.count > 500 { Text("And \((l.count - 500).formatted()) more. Type in the filter to find one.").font(.ui(size: 12)).foregroundStyle(Theme.ink2) }
        VStack(alignment: .leading, spacing: 10) {
            Heading("Where this comes from", note: "What macOS keeps, plus what Triage writes down while it's open. It keeps two weeks, on this Mac only.")
            Toggle("Write down when apps open and close, and when you come and go", isOn: $keep).toggleStyle(.skinCheck).onChange(of: keep) { _, v in if !made { PastLog.on = v } }
            HStack(spacing: 8) {
                Button("Copy All") { ClipboardStore.shared.copyText(PastSay.text(l)); said = "Copied." }
                Button("Forget…") { asking = "forget" }.help("Only what Triage wrote down. What macOS keeps stays.")
                if let said { Text(said).font(.ui(size: 12)).foregroundStyle(Theme.ink2) }
            }
        }
    }
    private func hours(_ l: [Beat]) -> [(at: Date, beats: [Beat])] {
        var o: [(at: Date, beats: [Beat])] = []
        for b in l { let h = Calendar.current.dateInterval(of: .hour, for: Date(timeIntervalSince1970: b.t))?.start ?? Date(timeIntervalSince1970: b.t); if o.last?.at == h { o[o.count - 1].beats.append(b) } else { o.append((h, [b])) } }
        return o
    }
}

/// The made-up night in the pictures.
enum RewindDemo {
    static var beats: [Beat] {
        let c = Calendar.current, start = c.startOfDay(for: Clock.now)
        func at(_ days: Int, _ h: Int, _ m: Int, _ s: Int = 0) -> Double { c.date(byAdding: DateComponents(day: days, hour: h, minute: m, second: s), to: start)!.timeIntervalSince1970 }
        return [Beat(t: at(-1, 22, 14), kind: "away", title: PastSay.left), Beat(t: at(-1, 22, 31), kind: "agent", title: "Claude Code started in website", detail: "Add the sign-up page"), Beat(t: at(-1, 23, 2), kind: "agent", title: "Your phone got an alert", detail: "Claude Code is finished"), Beat(t: at(-1, 23, 40), kind: "power", title: "The Mac went to sleep", detail: "Nobody had used it for a while."),
                Beat(t: at(0, 3, 12, 4), kind: "power", title: "The Mac woke up", detail: "A timer."), Beat(t: at(0, 3, 14, 40), kind: "change", title: "macOS 27.3 was installed", detail: "By Software Update."), Beat(t: at(0, 3, 21), kind: "power", title: "The Mac shut down"), Beat(t: at(0, 3, 23, 9), kind: "power", title: "The Mac started up"), Beat(t: at(0, 3, 26), kind: "busy", title: "The Mac was working hard", detail: "128 bpm. Spotlight was using the most."), Beat(t: at(0, 3, 58), kind: "power", title: "The Mac went to sleep", detail: "Nobody had used it for a while."),
                Beat(t: at(0, 7, 5), kind: "power", title: "The Mac woke up", detail: "The lid was opened."), Beat(t: at(0, 7, 6), kind: "away", title: PastSay.back, detail: "After 9 hours."), Beat(t: at(0, 7, 8), kind: "app", title: "Google Chrome opened")]
    }
}
