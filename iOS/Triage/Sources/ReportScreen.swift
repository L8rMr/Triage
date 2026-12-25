import SwiftUI

// GPU, fans, and sensors; the camera and mic; crashes; and browsers. The computer sends a headline and sections of rows,
// some with a button, and this draws whatever comes: a new report on the computer needs nothing new here.

struct ReportR: Decodable {
    struct Act: Decodable { var id: String; var label: String; var ask: String; var danger: Bool? }
    /// "Over 90%": a choice on a row; picking one runs its id like a button. `on` draws a switch, and flipping it runs `flip`.
    struct Choice: Decodable, Identifiable { var id: String; var label: String }
    struct Pick: Decodable { var label: String; var value: String; var options: [Choice] }
    struct Row: Decodable, Identifiable {
        var id: String; var title: String; var sub: String?; var value: String?; var bar: Double?; var tone: String?; var act: Act?
        var on: Bool?; var flip: String?; var picks: [Pick]?
    }
    struct Section: Decodable { var title: String; var note: String?; var rows: [Row] }
    var headline: String; var tone: String?; var live: Double?; var sections: [Section]
}

struct ReportScreen: View {
    let id: String, title: String, help: String
    @MainActor static var sensors: ReportScreen {
        ReportScreen(id: "sensors", title: "Temperatures and Fans", help: "How hot the \(W.mac) is, how fast its fans spin, and how hard the graphics chip is working and for which app. Updated every 2 seconds.")
    }
    @EnvironmentObject var link: MacLink
    @State private var report: ReportR?
    @State private var asking: ReportR.Act?
    @State private var working: String?
    @State private var error: String?
    @State private var toast: String?

    var body: some View {
        Page(title, sentence: report.map { $0.headline.hasSuffix(".") || $0.headline.hasSuffix("?") ? $0.headline : $0.headline + "." }, help: help) {
            if !link.supports("toolReport") {
                EmptyNote("info", "Update Triage on the \(W.mac) to use this")
            } else if let r = report {
                ForEach(Array(r.sections.enumerated()), id: \.offset) { _, s in
                    Section { ForEach(s.rows) { row($0) } } header: { Text(s.title).head() } footer: { if let n = s.note, !n.isEmpty { Text(n).head() } }
                }
            } else {
                Waiting("Checking…")
            }
        }
        .toolChrome(error: $error, toast: $toast)
        .refreshable { await load() }
        .ask({ (a: ReportR.Act) in a.ask }, about: $asking) { a in
            Button(a.label, role: a.danger == true ? .destructive : nil) { Task { await act(a) } }
        }
        .task {
            guard link.supports("toolReport") else { return }
            await load(first: true)
            while !Task.isCancelled {
                try? await Task.sleep(for: .seconds(max(report?.live ?? 0, 1)))
                if (report?.live ?? 0) > 0 { await load() }
            }
        }
    }

    private func load(first: Bool = false) async {
        do { if let r: ReportR = decode(try await link.call("toolReport", ["id": id], timeout: 60)) { report = r } }
        catch { if first, !Task.isCancelled { self.error = error.localizedDescription } }
    }

    private func act(_ a: ReportR.Act) async {
        working = a.id
        defer { working = nil }
        do {
            let d = try await link.call("reportAct", ["id": id, "act": a.id], timeout: 60)
            flash($toast, d["said"] as? String ?? "Done")
            await load()
        } catch { self.error = error.localizedDescription }
    }

    private func color(_ t: String?) -> Color {
        switch t { case "bad": return .coral; case "warn": return .amber; case "ok": return .healthy; default: return .phosphor }
    }

    private func row(_ r: ReportR.Row) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 10) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(r.title).type(.subheadline.weight(.semibold))
                    if let s = r.sub, !s.isEmpty { Text(s).type(.caption).foregroundStyle(r.tone == "warn" && (r.value ?? "").isEmpty ? Color.amber : Color.quiet) }
                }
                Spacer(minLength: 8)
                if let v = r.value, !v.isEmpty {
                    Text(v).type(.subheadline.weight(.semibold).monospacedDigit()).multilineTextAlignment(.trailing)
                        .foregroundStyle(r.tone == "bad" || r.tone == "warn" ? color(r.tone) : Color.ink)
                }
                if let on = r.on {
                    Toggle(r.title, isOn: Binding(get: { on }, set: { _ in Task { await act(.init(id: r.flip ?? "", label: r.title, ask: "")) } }))
                        .labelsHidden().disabled(working != nil || !link.canEdit)
                }
            }
            if let picks = r.picks, !picks.isEmpty {
                HStack(spacing: 10) {
                    ForEach(picks, id: \.label) { p in
                        Menu("\(p.label) \(p.value)") {
                            ForEach(p.options) { o in
                                Button { Task { await act(.init(id: o.id, label: o.label, ask: "")) } } label: {
                                    if o.label == p.value { Label(o.label, systemImage: "checkmark") } else { Text(o.label) }
                                }
                            }
                        }
                        .buttonStyle(.small).disabled(working != nil || !link.canEdit)
                    }
                }
            }
            if let b = r.bar { SizeBar(fraction: b, tone: r.tone == "bad" ? .warn : r.tone == "warn" ? .busy : .plain) }
            if let a = r.act, link.canEdit {
                Button(working == a.id ? "Working…" : a.label) { if a.ask.isEmpty { Task { await act(a) } } else { asking = a } }
                    .buttonStyle(.small).disabled(working != nil)
            }
        }
        .accessibilityElement(children: r.act == nil && r.on == nil ? .combine : .contain)
    }
}
